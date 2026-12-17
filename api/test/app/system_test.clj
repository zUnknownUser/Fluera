(ns app.system-test
  (:require [app.config.environment :as env]
            [app.infrastructure.database.pool :as pool]
            [app.system :as system]
            [clojure.test :refer [deftest is]])
  (:import [com.zaxxer.hikari HikariDataSource]
           [java.net InetAddress ServerSocket]
           [org.eclipse.jetty.server Server]))

(defn- configuration []
  ;; Porta HTTP efêmera. O pool não abre nenhuma conexão sem uma solicitação.
  (-> (system/config {"DB_URL" "jdbc:postgresql://127.0.0.1:1/test"
                      "DB_USER" "local" "POSTGRES_PASSWORD" "unused"
                      "API_HOST" "127.0.0.1"})
      (assoc-in [::system/server :options :port] 0)
      (assoc-in [::system/handler :emit!] (constantly nil))))

(deftest environment-limits
  (is (= 8080 (:port (env/http {}))))
  (is (= 9921 (:port (env/http {"PORT" "9921"}))))
  (doseq [options [{"PORT" "0"} {"PORT" "65536"} {"PORT" "invalid"}
                   {"API_HOST" " "} {"METRICS_WINDOW" "0"}
                   {"HTTP_MAX_BODY_BYTES" "-1"} {"HTTP_MAX_THREADS" "1"}
                   {"HTTP_STOP_TIMEOUT_MS" "0"}]]
    (is (thrown? clojure.lang.ExceptionInfo (env/http options)))))

(deftest lifecycle
  (let [instance (system/start! (configuration))]
    (try
      (is (.isRunning ^Server (::system/server instance)))
      (is (pos? (system/port instance)))
      (is (not (.isClosed ^HikariDataSource (::system/pool instance))))
      (finally (system/halt! instance)))
    (is (.isStopped ^Server (::system/server instance)))
    (is (.isClosed ^HikariDataSource (::system/pool instance)))))

(deftest partial-start-releases-pool
  (with-open [taken (ServerSocket. 0 1 (InetAddress/getByName "127.0.0.1"))]
    (let [created (atom nil)
          open pool/open!]
      (with-redefs [pool/open! #(reset! created (open %))]
        (is (thrown? Exception
                     (system/start! (assoc-in (configuration)
                                             [::system/server :options :port]
                                             (.getLocalPort taken)))))
        (is (some? @created))
        (is (.isClosed ^HikariDataSource @created))))))
