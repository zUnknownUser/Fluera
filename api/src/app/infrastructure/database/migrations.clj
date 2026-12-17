(ns app.infrastructure.database.migrations
  (:require [clojure.java.io :as io]
            [clojure.string :as str]
            [next.jdbc :as jdbc]
            [next.jdbc.result-set :as rs])
  (:import [java.nio.charset StandardCharsets]
           [java.security MessageDigest]
           [java.util HexFormat]))

;; Lista explícita, sem varrer o disco. Funciona também com recursos no classpath.
(def manifest ["001_schema_migrations.sql" "002_accounts.sql"])

(defn- checksum [^String sql]
  (.formatHex (HexFormat/of)
              (.digest (MessageDigest/getInstance "SHA-256")
                       (.getBytes sql StandardCharsets/UTF_8))))

(defn- load-migration [index filename]
  (let [version (inc index)]
    (when-not (and (re-matches #"[0-9]{3}_[a-z0-9_]+\.sql" filename)
                   (= version (parse-long (subs filename 0 3))))
      (throw (ex-info "Manifesto fora de sequência" {:version version})))
    (let [file (or (io/resource (str "migrations/" filename))
                   (throw (ex-info "Migração ausente" {:version version})))
          sql (str/replace (slurp file :encoding "UTF-8") #"\r\n?" "\n")]
      {:version version :migration_name filename :checksum (checksum sql) :sql sql})))

(def ^:private unqualified {:builder-fn rs/as-unqualified-lower-maps})

(defn- history [tx]
  (if (:present (jdbc/execute-one! tx ["SELECT to_regclass('schema_migrations') IS NOT NULL AS present"]
                                   unqualified))
    (jdbc/execute! tx ["SELECT version, migration_name, checksum FROM schema_migrations ORDER BY version"]
                   unqualified)
    []))

(defn- pending [planned applied]
  (let [expected (mapv #(dissoc % :sql) (take (count applied) planned))]
    (when-not (= expected applied)
      (throw (ex-info "Histórico incompatível com o manifesto" {:reason :history-mismatch})))
    (subvec planned (count applied))))

(defn migrate!
  "O histórico e o DDL são confirmados juntos. Execuções concorrentes são serializadas."
  [db]
  (let [planned (mapv load-migration (range) manifest)]
    (jdbc/with-transaction [tx db {:isolation :read-committed}]
      ;; O lock é liberado no commit ou rollback. Em READ COMMITTED a próxima
      ;; instrução enxerga as alterações de quem acabou de liberar o lock.
      (jdbc/execute-one! tx ["SELECT pg_advisory_xact_lock(1162761295, 1)"])
      (let [todo (pending planned (history tx))]
        (doseq [{:keys [version migration_name checksum sql]} todo]
          (jdbc/execute! tx [sql])
          (jdbc/execute-one! tx
                             ["INSERT INTO schema_migrations (version, migration_name, checksum)
                               VALUES (?, ?, ?)" version migration_name checksum]))
        {:version (count planned) :applied (count todo)}))))
