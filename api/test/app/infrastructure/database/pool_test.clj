(ns app.infrastructure.database.pool-test
  (:require [app.infrastructure.database.pool :as pool]
            [clojure.string :as str]
            [clojure.test :refer [deftest is testing]]))

(def local-env
  {"DB_URL" "jdbc:postgresql://db:5432/tutor"
   "DB_USER" "tutor"
   "POSTGRES_PASSWORD" "example-only"})

(deftest local-configuration
  (let [options (pool/settings local-env)]
    (is (= "jdbc:postgresql://db:5432/tutor" (:jdbc-url options)))
    (is (= "tutor" (:username options)))
    (is (= "example-only" ((:password-fn options))))
    (is (not (str/includes? (pr-str options) "example-only")))
    (is (= 5 (:maximum options)))
    (is (= 0 (:minimum options)))
    (is (= 1500 (:acquire-ms options)))))

(deftest railway-url
  (testing "DATABASE_URL prevalece e as credenciais são decodificadas uma vez"
    (let [url "postgres://u%3A1:p%40ss+%252F%3A@postgres.railway.internal/railway?sslmode=require"
          options (pool/settings (assoc local-env "DATABASE_URL" url))]
      (is (= "jdbc:postgresql://postgres.railway.internal:5432/railway" (:jdbc-url options)))
      (is (= "u:1" (:username options)))
      (is (= "p@ss+%2F:" ((:password-fn options))))
      (is (= "require" (:sslmode options)))))
  (testing "porta explícita e IPv6"
    (is (= "jdbc:postgresql://[::1]:25432/db"
           (:jdbc-url (pool/settings {"DATABASE_URL" "postgresql://test:x@[::1]:25432/db"}))))))

(deftest unsafe-or-incomplete-configuration
  (doseq [env [{}
               (dissoc local-env "DB_USER")
               (dissoc local-env "POSTGRES_PASSWORD")
               (assoc local-env "DB_URL" "jdbc:postgresql://u:p@db/tutor")
               (assoc local-env "DB_POOL_MIN" "6")
               (assoc local-env "DB_POOL_MAX" "0")
               (assoc local-env "DB_ACQUIRE_TIMEOUT_MS" "100")
               (assoc local-env "DB_QUERY_TIMEOUT_SECONDS" "NaN")
               (assoc local-env "DB_SOCKET_TIMEOUT_SECONDS" "2")
               {"DATABASE_URL" "postgres://db/tutor"}
               {"DATABASE_URL" "postgres://a:b@db/tutor?options=other"}
               {"DATABASE_URL" "postgres://a:b@db:65536/tutor"}
               {"DATABASE_URL" "postgres://a:b@db/tutor#fragment"}
               {"DATABASE_URL" "postgres://user:secret with spaces@db/tutor"}]]
    (is (thrown? clojure.lang.ExceptionInfo (pool/settings env))))
  (try
    (pool/settings {"DATABASE_URL" "postgres://u:do not print@localhost/db"})
    (is false)
    (catch clojure.lang.ExceptionInfo e
      (is (= {:field "DATABASE_URL"} (ex-data e)))
      (is (nil? (ex-cause e)))
      (is (not (str/includes? (ex-message e) "do not print"))))))

(deftest pool-lifecycle-without-opening-a-connection
  (let [ds (pool/open! (pool/settings local-env))]
    (try
      (is (= 5 (:max (pool/stats ds))))
      (is (zero? (:active (pool/stats ds))))
      (finally (pool/close! ds)))
    (is (.isClosed ds))
    (is (false? (pool/available? ds)))
    (is (zero? (:query-ms (pool/probe ds))))))
