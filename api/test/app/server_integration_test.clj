(ns app.server-integration-test
  (:require [app.infrastructure.firebase :as firebase]
            [app.infrastructure.openai :as openai]
            [app.infrastructure.elevenlabs :as elevenlabs]
            [app.infrastructure.wav :as wav]
            [app.system :as system]
            [clojure.java.io :as io]
            [clojure.string :as str]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json])
  (:import [com.sun.net.httpserver HttpExchange HttpHandler HttpServer]
           [java.net InetSocketAddress URI]
           [java.net.http HttpClient HttpRequest HttpRequest$BodyPublishers HttpResponse$BodyHandlers]
           [java.time Duration]))

(defn- request [^HttpClient client port path]
  (let [req (-> (HttpRequest/newBuilder (URI. (str "http://127.0.0.1:" port path)))
                (.timeout (Duration/ofSeconds 5))
                (.header "X-Request-Id" "test-123")
                .GET .build)
        res (.send client req (HttpResponse$BodyHandlers/ofString))]
    (is (= "test-123" (.orElse (.firstValue (.headers res) "X-Request-Id") "")))
    [(.statusCode res) (json/read-value (.body res))]))

(deftest live-http-and-database
  (let [config (system/config {"DATABASE_URL" (or (System/getenv "TEST_DATABASE_URL") "")
                               "API_HOST" "127.0.0.1"})
        client (HttpClient/newHttpClient)]
    (when-not (str/ends-with? (get-in config [::system/pool :database]) "_test")
      (throw (ex-info "Exige um banco de teste" {})))
    (let [instance (system/start! (assoc-in config [::system/server :options :port] 0))
          call #(request client (system/port instance) %)]
      (try
        (is (= [200 {"status" "ok"}] (call "/health")))
        (is (= [200 {"status" "ready"}] (call "/ready")))
        (is (= [200 {"apiVersion" "v1"}] (call "/v1/system/info")))
        (is (= [404 {"code" "not_found" "requestId" "test-123"}] (call "/v1/unknown")))
        (is (= 400 (first (call "/ready?extra=1"))))
        ;; Falha real na aquisição após fechar somente o pool deste teste.
        (.close ^com.zaxxer.hikari.HikariDataSource (::system/pool instance))
        (is (= [503 {"code" "not_ready" "requestId" "test-123"}] (call "/ready")))
        (is (= [200 {"status" "ok"}] (call "/health")))
        (finally (system/halt! instance))))))

(defn- respond [calls answer]
  (reify HttpHandler
    (handle [_ exchange]
      (with-open [^HttpExchange exchange exchange]
        (swap! calls conj [(.getRequestMethod exchange)
                           (.getFirst (.getRequestHeaders exchange) "Authorization")
                           (json/read-value (.getRequestBody exchange))])
        (let [bytes (json/write-value-as-bytes
                     {:status "completed"
                      :output [{:type "message" :role "assistant" :status "completed"
                                :content [{:type "output_text"
                                           :text (json/write-value-as-string answer)}]}]})]
          (.sendResponseHeaders exchange 200 (alength bytes))
          (.write (.getResponseBody exchange) bytes))))))

(defn- respond-voice [calls output]
  (reify HttpHandler
    (handle [_ exchange]
      (with-open [^HttpExchange exchange exchange]
        (let [headers (.getRequestHeaders exchange)
              [status type bytes] @output]
          (swap! calls conj {:method (.getRequestMethod exchange)
                             :uri (str (.getRequestURI exchange))
                             :auth (.getFirst headers "Authorization")
                             :key (.getFirst headers "xi-api-key")
                             :payload (json/read-value (.getRequestBody exchange))})
          (.set (.getResponseHeaders exchange) "Content-Type" type)
          (.sendResponseHeaders exchange status 0)
          (.write (.getResponseBody exchange) ^bytes bytes))))))

(defn- verify-voice [^HttpClient client port calls output events]
  (let [url (URI. (str "http://127.0.0.1:" port "/v1/conversation/voice"))
        body (json/write-value-as-bytes {:text "How can I help?"})
        request (-> (HttpRequest/newBuilder url)
                    (.timeout (Duration/ofSeconds 5))
                    (.header "Content-Type" "application/json")
                    (.header "Authorization" "Bearer synthetic")
                    (.POST (HttpRequest$BodyPublishers/ofByteArray body))
                    (.build))
        audio (wav/encode (byte-array [1 2 3 4]))
        response (.send client request (HttpResponse$BodyHandlers/ofByteArray))
        {:keys [method uri auth key payload]} (first @calls)]
    (is (= 200 (.statusCode response)))
    (is (= "audio/wav" (.orElse (.firstValue (.headers response) "Content-Type") "")))
    (is (= "no-store" (.orElse (.firstValue (.headers response) "Cache-Control") "")))
    (is (= (seq audio) (seq (.body response))))
    (is (= 1 (count @calls)))
    (is (= "POST" method))
    (is (= "/v1/text-to-speech/k3aBLZ4CYlclaAsNbEhg?output_format=pcm_24000" uri))
    (is (nil? auth))
    (is (= "voice-fixture" key))
    (is (= {"text" "How can I help?" "model_id" "eleven_flash_v2_5" "language_code" "en"
            "voice_settings" {"speed" 0.96 "stability" 0.48 "similarity_boost" 0.8 "use_speaker_boost" true}}
           payload))
    (doseq [bad [[402 "application/json" (json/write-value-as-bytes
                                          {:detail {:code "paid_plan_required" :message "private-error"}})]
                 [403 "application/json" (.getBytes "private-error" "UTF-8")]
                 [200 "application/json" (.getBytes "private-body" "UTF-8")]
                 [200 "audio/pcm" (byte-array 3)]]]
      (reset! output bad)
      (let [failure (.send client request (HttpResponse$BodyHandlers/ofString))]
        (is (= 503 (.statusCode failure)))
        (is (= "not_ready" (get (json/read-value (.body failure)) "code")))
        (is (not (str/includes? (.body failure) "private")))))
    (is (= ["payment_required" "provider_access" "invalid_audio" "invalid_audio"]
           (mapv :reason (filter #(= "voice.unavailable" (:event %)) @events))))
    (is (not (re-find #"private-|voice-fixture|How can I help|test-user" (pr-str @events))))))

(deftest conversation-over-http-with-local-provider
  (let [path "/v1/conversation/turn"
        op (get-in (json/read-value (io/resource "openapi.json")) ["paths" path "post"])
        body (get-in op ["requestBody" "content" "application/json" "example"])
        reply (get-in op ["responses" "200" "content" "application/json" "example"])
        config (system/config {"DB_URL" "jdbc:postgresql://127.0.0.1:1/unused_test"
                               "DB_USER" "local" "POSTGRES_PASSWORD" "unused"
                               "API_HOST" "127.0.0.1" "OPEN_AI_KEY" "fixture"
                               "ELEVENLABS_API_KEY" "voice-fixture"})
        calls (atom [])
        events (atom [])
        voice-calls (atom [])
        voice-output (atom [200 "audio/pcm;rate=24000" (byte-array [1 2 3 4])])
        stub (HttpServer/create (InetSocketAddress. "127.0.0.1" 0) 0)
        endpoint (URI. (str "http://127.0.0.1:" (.getPort (.getAddress stub)) "/v1/responses"))]
    (.createContext stub "/v1/responses" (respond calls (dissoc reply "completed")))
    (.createContext stub "/v1/text-to-speech/" (respond-voice voice-calls voice-output))
    (.start stub)
    (try
      (with-redefs [openai/responses-uri endpoint
                    elevenlabs/origin (.resolve endpoint "/")
                    firebase/service (fn [_] {:verify-uid (constantly "test-user") :close! (fn [])})]
        (let [instance (system/start! (-> config
                                         (assoc-in [::system/handler :emit!] #(swap! events conj %))
                                         (assoc-in [::system/server :options :port] 0)))
              url (URI. (str "http://127.0.0.1:" (system/port instance) path))
              client (HttpClient/newHttpClient)
              send (fn [authorized?]
                     (let [builder (-> (HttpRequest/newBuilder url)
                                       (.timeout (Duration/ofSeconds 10))
                                       (.header "Content-Type" "application/json")
                                       (.POST (HttpRequest$BodyPublishers/ofByteArray (json/write-value-as-bytes body))))]
                       (when authorized? (.header builder "Authorization" "Bearer synthetic"))
                       (.send client (.build builder) (HttpResponse$BodyHandlers/ofString))))]
          (try
            (is (= 401 (.statusCode (send false))))
            (is (empty? @calls))
            (let [response (send true)
                  [method auth data] (first @calls)]
              (is (= 200 (.statusCode response)))
              (is (= reply (json/read-value (.body response))))
              (is (= 1 (count @calls)))
              (is (= "POST" method))
              (is (= "Bearer fixture" auth))
              (is (= (get body "turns") (json/read-value (get data "input"))))
              (is (false? (get data "store"))))
            (is (empty? @voice-calls))
            (verify-voice client (system/port instance) voice-calls voice-output events)
            (is (= 1 (count @calls)))
            (finally (system/halt! instance)))))
      (finally (.stop stub 0)))))
