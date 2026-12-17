(ns app.infrastructure.database.pool
  (:require [app.config.environment :as config]
            [clojure.string :as str]
            [next.jdbc :as jdbc]
            [next.jdbc.result-set :as rs])
  (:import [com.zaxxer.hikari HikariConfig HikariDataSource]
           [java.net URI URISyntaxException URLDecoder]
           [java.nio.charset StandardCharsets]
           [java.sql SQLException]
           [javax.sql DataSource]))

(defn- invalid! [field]
  ;; Nunca anexar a URL original ou uma exceção de parsing que a contenha.
  (throw (ex-info "Configuração do PostgreSQL inválida" {:field field})))

(defn- decode-user-info [s]
  ;; Em userinfo, '+' é literal. URLDecoder trata '+' como espaço em formulários.
  (when s
    (URLDecoder/decode (str/replace s "+" "%2B") StandardCharsets/UTF_8)))

(defn- connection-settings [env]
  (let [railway? (not (str/blank? (get env "DATABASE_URL")))
        field (if railway? "DATABASE_URL" "DB_URL")
        raw (get env field "")
        address (cond
                  railway? raw
                  (str/starts-with? raw "jdbc:postgresql://") (subs raw 5)
                  :else (invalid! field))
        uri (try (URI. address) (catch URISyntaxException _ (invalid! field)))
        host (.getHost uri)
        port (if (= -1 (.getPort uri)) 5432 (.getPort uri))
        database (second (re-matches #"/([A-Za-z0-9_-]{1,63})" (or (.getRawPath uri) "")))
        user-info (.getRawUserInfo uri)
        [username password] (if railway?
                              (mapv decode-user-info (str/split (or user-info "") #":" 2))
                              [(get env "DB_USER") (get env "POSTGRES_PASSWORD")])
        query (.getRawQuery uri)
        ssl (when query
              (second (re-matches #"sslmode=(disable|allow|prefer|require|verify-ca|verify-full)" query)))]
    (when-not (and (#{"postgres" "postgresql"} (.getScheme uri))
                   host (<= 1 port 65535) database
                   (nil? (.getRawFragment uri))
                   (or railway? (nil? user-info))
                   (or (nil? query) ssl)
                   (not (str/blank? username)) (not (str/blank? password)))
      (invalid! field))
    {:jdbc-url (str "jdbc:postgresql://" host ":" port "/" database)
     :database database
     :username username
     ;; Evita materializar a senha ao imprimir o mapa de configuração do Integrant.
     :password-fn (constantly password)
     :sslmode (or ssl "prefer")}))

(defn settings
  "Lê apenas o mapa de ambiente recebido. Não abre conexões."
  [env]
  (let [maximum (config/setting env "DB_POOL_MAX" 5 1 128)
        query (config/setting env "DB_QUERY_TIMEOUT_SECONDS" 2 1 120)]
    (merge (connection-settings env)
           {:maximum maximum
            :minimum (config/setting env "DB_POOL_MIN" 0 0 maximum)
            :acquire-ms (config/setting env "DB_ACQUIRE_TIMEOUT_MS" 1500 500 60000)
            :connect-seconds (config/setting env "DB_CONNECT_TIMEOUT_SECONDS" 3 1 60)
            :query-seconds query
            :socket-seconds (config/setting env "DB_SOCKET_TIMEOUT_SECONDS" 10 (inc query) 180)})))

(defn open! ^HikariDataSource
  [{:keys [jdbc-url username password-fn sslmode maximum minimum acquire-ms
           connect-seconds query-seconds socket-seconds]}]
  (HikariDataSource.
   (doto (HikariConfig.)
     (.setJdbcUrl jdbc-url)
     (.setUsername username)
     (.setPassword (password-fn))
     (.setMaximumPoolSize (int maximum))
     (.setMinimumIdle (int minimum))
     ;; Não acoplar liveness à disponibilidade inicial do PostgreSQL.
     (.setInitializationFailTimeout -1)
     (.setConnectionTimeout (long acquire-ms))
     (.setValidationTimeout (long (min 1000 (quot acquire-ms 2))))
     (.addDataSourceProperty "sslmode" sslmode)
     (.addDataSourceProperty "connectTimeout" (str connect-seconds))
     (.addDataSourceProperty "socketTimeout" (str socket-seconds))
     (.addDataSourceProperty "options" (str "-c statement_timeout=" (* 1000 query-seconds))))))

(defn close! [^HikariDataSource ds]
  (.close ds))

(defn stats [^HikariDataSource ds]
  (let [pool (.getHikariPoolMXBean ds)]
    {:active (.getActiveConnections pool)
     :idle (.getIdleConnections pool)
     :total (.getTotalConnections pool)
     :waiting (.getThreadsAwaitingConnection pool)
     :max (.getMaximumPoolSize ds)}))

(defn- elapsed-ms [start]
  (/ (double (- (System/nanoTime) start)) 1e6))

(defn probe
  "Mede separadamente a espera pelo pool e a ida e volta do SELECT 1."
  [^DataSource ds]
  (let [start (System/nanoTime)]
    (try
      (with-open [connection (.getConnection ds)]
        (let [acquire-ms (elapsed-ms start)
              query-start (System/nanoTime)
              available? (try
                           (= 1 (:ok (jdbc/execute-one! connection ["SELECT 1 AS ok"]
                                                       {:builder-fn rs/as-unqualified-lower-maps})))
                           (catch SQLException _ false))]
          {:available? available? :acquire-ms acquire-ms :query-ms (elapsed-ms query-start)}))
      (catch SQLException _
        {:available? false :acquire-ms (elapsed-ms start) :query-ms 0.0}))))

(defn available? [ds]
  (:available? (probe ds)))
