(ns app.infrastructure.database.integration-test
  (:require [app.infrastructure.database.migrations :as migrations]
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
      (is (= {:version 1 :applied 1} (migrations/migrate! conn)))
      (is (= {:version 1 :applied 0} (migrations/migrate! conn)))
      (is (= [{:tablename "schema_migrations"}]
             (jdbc/execute! conn ["SELECT tablename FROM pg_catalog.pg_tables
                                   WHERE schemaname = current_schema()"]
                            {:builder-fn rs/as-unqualified-lower-maps})))
      (jdbc/execute! conn ["UPDATE schema_migrations SET checksum = repeat('0', 64)"])
      (is (thrown-with-msg? clojure.lang.ExceptionInfo #"Histórico incompatível"
                            (migrations/migrate! conn))))))

(deftest transactional-ddl-rollback
  (with-schema
    (fn [_ conn _]
      (with-redefs [migrations/manifest (conj migrations/manifest "002_force_rollback.sql")]
        (is (thrown? SQLException (migrations/migrate! conn))))
      ;; O histórico criado pela primeira migração também deve ter sido desfeito.
      (is (= {:version 1 :applied 1} (migrations/migrate! conn))))))

(deftest concurrent-migrators
  (with-schema
    (fn [ds conn schema]
      (with-open [^Connection other (.getConnection ds)]
        (.setSchema other schema)
        (let [start (promise)
              first-run (future @start (migrations/migrate! conn))
              second-run (future @start (migrations/migrate! other))]
          (deliver start true)
          (is (= [0 1] (sort (map :applied [@first-run @second-run])))))))))
