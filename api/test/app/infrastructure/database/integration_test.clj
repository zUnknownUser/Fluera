(ns app.infrastructure.database.integration-test
  (:require [app.config.environment :as env]
            [app.infrastructure.http.routes :as routes]
            [jsonista.core :as json]
            [app.infrastructure.database.migrations :as migrations]
            [app.infrastructure.database.accounts :as accounts]
            [app.infrastructure.database.pool :as pool]
            [clojure.string :as str]
            [clojure.test :refer [deftest is]]
            [next.jdbc :as jdbc]
            [next.jdbc.result-set :as rs])
  (:import [java.sql Connection SQLException]
           [java.util UUID]))

(defn- test-settings []
  ;; Não herdar a URL do banco do serviço, mesmo que esteja presente no shell.
  (when (str/blank? (System/getenv "TEST_DATABASE_URL"))
    (throw (ex-info "Defina TEST_DATABASE_URL para executar a integração" {})))
  (let [settings (pool/settings {"DATABASE_URL" (System/getenv "TEST_DATABASE_URL")})]
    (when-not (str/ends-with? (:database settings) "_test")
      (throw (ex-info "TEST_DATABASE_URL precisa apontar para um banco com sufixo _test" {})))
    settings))

(defn- with-schema [test-fn]
  (let [options (test-settings)
        schema (str "t_" (str/replace (str (UUID/randomUUID)) "-" ""))]
    (with-open [ds (pool/open! options)
                conn (.getConnection ds)]
      (when-not (= (:database options) (.getCatalog conn))
        (throw (ex-info "O banco conectado difere do banco de teste solicitado" {})))
      ;; O identificador é criado aqui, exclusivamente com UUID hexadecimal.
      (jdbc/execute! conn [(str "CREATE SCHEMA " schema)])
      (try
        (.setSchema conn schema)
        (test-fn ds conn schema)
        (finally
          (jdbc/execute! conn [(str "DROP SCHEMA " schema " CASCADE")]))))))

(deftest connectivity
  (with-schema
    (fn [ds _ _]
      (let [{:keys [available? query-ms acquire-ms]} (pool/probe ds)]
        (is available?)
        (is (<= 0.0 query-ms))
        (is (<= 0.0 acquire-ms))
        (is (pos? (:active (pool/stats ds))))))))

(deftest technical-migration-and-checksum
  (with-schema
    (fn [_ conn _]
      (is (= {:version 2 :applied 2} (migrations/migrate! conn)))
      (is (= {:version 2 :applied 0} (migrations/migrate! conn)))
      (is (= [{:tablename "accounts"} {:tablename "schema_migrations"}]
             (jdbc/execute! conn ["SELECT tablename FROM pg_catalog.pg_tables
                                   WHERE schemaname = current_schema() ORDER BY tablename"]
                            {:builder-fn rs/as-unqualified-lower-maps})))
      (jdbc/execute! conn ["UPDATE schema_migrations SET checksum = repeat('0', 64)"])
      (is (thrown-with-msg? clojure.lang.ExceptionInfo #"Histórico incompatível"
                            (migrations/migrate! conn))))))

(deftest transactional-ddl-rollback
  (with-schema
    (fn [_ conn _]
      (with-redefs [migrations/manifest (conj migrations/manifest "003_force_rollback.sql")]
        (is (thrown? SQLException (migrations/migrate! conn))))
      ;; O histórico criado pela primeira migração também deve ter sido desfeito.
      (is (= {:version 2 :applied 2} (migrations/migrate! conn))))))

(deftest concurrent-migrators
  (with-schema
    (fn [ds conn schema]
      (with-open [^Connection other (.getConnection ds)]
        (.setSchema other schema)
        (let [start (promise)
              first-run (future @start (migrations/migrate! conn))
              second-run (future @start (migrations/migrate! other))]
          (deliver start true)
          (is (= [0 2] (sort (map :applied [@first-run @second-run])))))))))

(deftest accounts-storage-crud
  (with-schema
    (fn [_ conn _]
      (migrations/migrate! conn)
      (is (nil? (accounts/find-by-uid conn "u1")))
      (is (= {:firebase_uid "u1" :display_name "Ana"} (accounts/create! conn "u1" "Ana")))
      (is (= "Ana" (:display_name (accounts/create! conn "u1" "Ignored"))))
      (is (= "Bia'; --" (:display_name (accounts/update! conn "u1" "Bia'; --"))))
      (is (nil? (accounts/update! conn "u2" "No account")))
      (is (= "Bia'; --" (:display_name (accounts/delete! conn "u1"))))
      (is (nil? (accounts/find-by-uid conn "u1")))
      (is (thrown? SQLException (accounts/create! conn "u2" (apply str (repeat 101 "a"))))))))

(deftest account-http-with-postgres
  (with-schema
    (fn [_ conn _]
      (migrations/migrate! conn)
      (let [handler (routes/handler
                     {:data-source conn
                      :verify-uid (fn [token]
                                    (case token "one" "u1" "two" "u2"
                                          (throw (ex-info "invalid" {:reason :unauthenticated}))))
                      :options (assoc (env/http {}) :max-body 1024 :slow-db-ms 5)
                      :emit! (fn [_] nil)
                      :new-id (constantly "generated")
                      :probe (fn [] {:available? true :acquire-ms 0.0 :query-ms 0.0})
                      :pool-stats (fn [] {:waiting 0})})
            req (fn [method token payload]
                  (handler {:uri "/v1/account" :request-method method
                            :headers (cond-> {"x-request-id" "it-1"}
                                       token (assoc "authorization" (str "Bearer " token))
                                       payload (assoc "content-type" "application/json"))
                            :body (when payload
                                    (java.io.ByteArrayInputStream. (.getBytes ^String payload "UTF-8")))}))
            body (fn [response] (json/read-value (:body response)))]
        (is (= 401 (:status (req :get nil nil))))
        (is (= 200 (:status (req :post "one" "{\"displayName\":\"Ana\"}"))))
        (is (= {"firebaseUid" "u1" "displayName" "Ana"} (body (req :get "one" nil))))
        (is (= 404 (:status (req :get "two" nil))))
        (is (= 404 (:status (req :put "two" "{\"displayName\":\"Bia\"}"))))
        (is (= 404 (:status (req :delete "two" nil))))
        (is (= 200 (:status (req :post "two" "{\"displayName\":\"Bia\"}"))))
        (is (= "Anita" (get (body (req :put "one" "{\"displayName\":\"Anita\"}")) "displayName")))
        (is (= "Bia" (get (body (req :get "two" nil)) "displayName")))
        (is (= 200 (:status (req :delete "one" nil))))
        (is (= 404 (:status (req :get "one" nil))))
        (is (= "Bia" (get (body (req :get "two" nil)) "displayName")))))))
