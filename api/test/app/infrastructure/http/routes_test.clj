(ns app.infrastructure.http.routes-test
  (:require [app.config.environment :as env]
            [app.infrastructure.http.contract :as contract]
            [app.infrastructure.database.accounts :as accounts]
            [app.infrastructure.http.middleware :as middleware]
            [app.infrastructure.http.routes :as routes]
            [clojure.java.io :as io]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json])
  (:import [java.io ByteArrayInputStream]))

(defn- deps [logs]
  {:options (assoc (env/http {}) :max-body 8 :slow-db-ms 5)
   :emit! #(swap! logs conj %)
   :new-id (constantly "generated")
   :probe! (fn [] {:available? true :acquire-ms 2.0 :query-ms 8.0})
   :pool-stats (fn [] {:waiting 0})})

(defn- get-request [uri]
  {:request-method :get :uri uri :headers {"x-request-id" "abc-123"}})

(defn- body [response]
  (json/read-value (:body response)))

(deftest openapi-matches-http
  (let [handler (routes/handler (deps (atom [])))
        spec (json/read-value (io/resource "openapi.json"))]
    (is (= (set (keys contract/validators)) (set (keys (get spec "paths")))))
    (doseq [[path operations] (dissoc (get spec "paths") "/v1/account" "/v1/conversation/turn" "/v1/conversation/voice" "/v1/social/voice")]
      (let [response (handler (get-request path))]
        (is (= ["get"] (keys operations)))
        (is (= 200 (:status response)))
        (is (= "abc-123" (get-in response [:headers "X-Request-Id"])))
        (is (= "no-store" (get-in response [:headers "Cache-Control"])))
        (is (= (get-in operations ["get" "responses" "200" "content" "application/json" "example"])
               (body response)))))
    (doseq [[status code] contract/errors]
      (is (= code (get-in spec ["components" "responses" (str "Error" status)
                                "content" "application/json" "example" "code"]))))))

(deftest response-boundaries
  (let [logs (atom [])
        handler (routes/handler (deps logs))
        stream #(ByteArrayInputStream. (byte-array %))]
    (doseq [[status override] [[404 {:uri "/unknown/do-not-log"}]
                               [405 {:request-method :post}]
                               [405 {:request-method :options}]
                               [400 {:query-string "token=do-not-log"}]
                               [400 {:headers {"content-length" "invalid"}}]
                               [400 {:headers {"content-length" "-1"}}]
                               [400 {:body (stream 1)}]
                               [400 {:body (stream 8)}]
                               [413 {:headers {"content-length" "9"}}]
                               [413 {:body (stream 9)}]]]
      (let [response (handler (merge (get-request "/health") override))]
        (is (= status (:status response)))
        (is (= {"code" (contract/errors status)
                "requestId" (get-in response [:headers "X-Request-Id"])}
               (body response)))
        (when (= 405 status) (is (= "GET" (get-in response [:headers "Allow"]))))))
    (doseq [id [nil "" "do-not-log\r\n" "bad\n" (apply str (repeat 65 "a"))]]
      (let [response (handler (assoc-in (get-request "/health") [:headers "x-request-id"] id))]
        (is (= "generated" (get-in response [:headers "X-Request-Id"])))))
    (is (not (re-find #"do-not-log" (pr-str @logs))))))

(deftest no-db-in-independent-probes
  (let [logs (atom [])
        handler (routes/handler (assoc (deps logs) :probe! #(throw (Exception. "password"))))]
    (is (= 200 (:status (handler (get-request "/health")))))
    (is (= 200 (:status (handler (get-request "/v1/system/info")))))
    (let [response (handler (get-request "/ready"))]
      (is (= 500 (:status response)))
      (is (= "internal_error" (get (body response) "code")))
      (is (not (re-find #"password" (pr-str [response @logs])))))
    (is (some #(= "http.error" (:event %)) @logs))))

(deftest output-schema-blocks-unexpected-fields
  (let [handler (middleware/install
                 (constantly {:status 200 :body {:status "ok" :secret "private"}})
                 (deps (atom [])))
        response (handler (get-request "/health"))]
    (is (= 500 (:status response)))
    (is (= {"code" "internal_error" "requestId" "abc-123"} (body response)))))

(deftest readiness-and-observation
  (let [logs (atom [])
        ticks (atom 0)
        handler (routes/handler
                 (assoc (deps logs)
                        :nano-time #(swap! ticks + 15000000)
                        :probe! (constantly {:available? false :acquire-ms 2.0 :query-ms 8.0})))
        response (handler (get-request "/ready"))
        [slow request] @logs]
    (is (= 503 (:status response)))
    (is (= {"code" "not_ready" "requestId" "abc-123"} (body response)))
    (is (= "db.slow" (:event slow)))
    (is (= "abc-123" (:requestId slow) (:requestId request)))
    (is (= 10.0 (:dbMs request)))
    (is (= 5.0 (:processingMs request)))
    (is (= 15.0 (:durationMs request)))
    (is (zero? (get-in request [:pool :waiting])))))

(defn- account-request [method token payload]
  {:uri "/v1/account" :request-method method
   :headers (cond-> {"x-request-id" "abc-123"}
              token (assoc "authorization" (str "Bearer " token))
              payload (assoc "content-type" "application/json"))
   :body (when payload (ByteArrayInputStream. (.getBytes ^String payload "UTF-8")))})

(deftest account-crud-and-boundaries
  (let [rows (atom {})
        logs (atom [])
        verify (fn [token]
                 (case token
                   "good" "user-123"
                   "other" "user-456"
                   "down" (throw (Exception. "unavailable"))
                   (throw (ex-info "invalid" {:reason :unauthenticated}))))
        handler (routes/handler (assoc (deps logs) :data-source :test :verify-uid verify
                                      :options (assoc (:options (deps logs)) :max-body 1024)))
        req #(handler (account-request %1 %2 %3))
        row (fn [uid name] {:firebase_uid uid :display_name name})]
    (with-redefs [accounts/find-by-uid (fn [_ uid] (get @rows uid))
                  accounts/create! (fn [_ uid name] (swap! rows #(if (contains? % uid) % (assoc % uid (row uid name)))) (get @rows uid))
                  accounts/update! (fn [_ uid name] (when (contains? @rows uid) (swap! rows assoc uid (row uid name)) (get @rows uid)))
                  accounts/delete! (fn [_ uid] (let [old (get @rows uid)] (swap! rows dissoc uid) old))]
      (is (= 401 (:status (req :get nil nil))))
      (is (= 401 (:status (req :get "bad" nil))))
      (is (= 503 (:status (req :get "down" nil))))
      (is (= 400 (:status (req :post "good" "{broken"))))
      (is (= 400 (:status (req :post "good" "{\"displayName\":\"Ana\",\"uid\":\"other\"}"))))
      (is (= 413 (:status (req :post "good" (apply str (repeat 1025 "x"))))))
      (is (= 405 (:status (req :patch "good" nil))))
      (is (= 200 (:status (req :post "good" "{\"displayName\":\"Ana\"}"))))
      (is (= {"firebaseUid" "user-123" "displayName" "Ana"} (body (req :get "good" nil))))
      (is (= "Ana" (get (body (req :post "good" "{\"displayName\":\"Ignored\"}")) "displayName")))
      (is (= 404 (:status (req :get "other" nil))))
      (is (= "Bia" (get (body (req :put "good" "{\"displayName\":\"Bia\"}")) "displayName")))
      (is (= 404 (:status (req :delete "other" nil))))
      (is (= 200 (:status (req :delete "good" nil))))
      (is (= 404 (:status (req :get "good" nil))))
      (is (not (clojure.string/includes? (pr-str @logs) "Bearer good"))))))

(deftest social-voice-http
  (let [handler (routes/handler (assoc (deps (atom [])) :verify-uid identity
                                 :social-voice-config {:url "wss://voice.example.org" :key "key" :secret "secret"}))
        request (fn [token content]
                  {:request-method :post :uri "/v1/social/voice"
                   :headers (cond-> {"content-type" "application/json" "x-request-id" "abc-123"}
                              token (assoc "authorization" (str "Bearer " token)))
                   :body (ByteArrayInputStream. (.getBytes content "UTF-8"))})
        response (handler (request "personA" "{}"))]
    (is (= 200 (:status response)))
    (is (= "no-store" (get-in response [:headers "Cache-Control"])))
    (is (= "wss://voice.example.org" (get (body response) "url")))
    (is (string? (get (body response) "token")))
    (is (= 429 (:status (handler (request "personA" "{}")))))
    (is (= 401 (:status (handler (request nil "{}")))))
    (is (= 400 (:status (handler (request "personB" "[]")))))
    (is (= 405 (:status (handler (get-request "/v1/social/voice")))))))
