(ns app.server-integration-test
  (:require [app.system :as system]
            [clojure.string :as str]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json])
  (:import [java.net URI]
           [java.net.http HttpClient HttpRequest HttpResponse$BodyHandlers]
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
