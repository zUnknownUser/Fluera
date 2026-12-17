(ns app.server-integration-test
  (:require [app.infrastructure.firebase :as firebase]
            [app.infrastructure.openai :as openai]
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

(deftest conversation-over-http-with-local-provider
  (let [path "/v1/conversation/turn"
        op (get-in (json/read-value (io/resource "openapi.json")) ["paths" path "post"])
        body (get-in op ["requestBody" "content" "application/json" "example"])
        reply (get-in op ["responses" "200" "content" "application/json" "example"])
        config (system/config {"DB_URL" "jdbc:postgresql://127.0.0.1:1/unused_test"
                               "DB_USER" "local" "POSTGRES_PASSWORD" "unused"
                               "API_HOST" "127.0.0.1" "OPEN_AI_KEY" "fixture"})
        calls (atom [])
        stub (HttpServer/create (InetSocketAddress. "127.0.0.1" 0) 0)
        endpoint (URI. (str "http://127.0.0.1:" (.getPort (.getAddress stub)) "/v1/responses"))]
    (.createContext stub "/v1/responses" (respond calls (dissoc reply "completed")))
    (.start stub)
    (try
      (with-redefs [openai/responses-uri endpoint
                    firebase/service (fn [_] {:verify-uid (constantly "test-user") :close! (fn [])})]
        (let [instance (system/start! (assoc-in config [::system/server :options :port] 0))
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
            (finally (system/halt! instance)))))
      (finally (.stop stub 0)))))
