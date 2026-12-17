(ns app.config.environment
  (:require [clojure.string :as str]))

(defn setting [env key fallback minimum maximum]
  (let [value (parse-long (get env key (str fallback)))]
    (when-not (and value (<= minimum value maximum))
      (throw (ex-info "Limite de configuração inválido" {:field key})))
    value))

(defn http [env]
  (let [host (get env "API_HOST" "0.0.0.0")]
    (when (str/blank? host)
      (throw (ex-info "Endereço inválido" {:field "API_HOST"})))
    {:host host
     :port (setting env "PORT" 8080 1 65535)
     :idle-ms (setting env "HTTP_IDLE_TIMEOUT_MS" 10000 500 120000)
     :stop-ms (setting env "HTTP_STOP_TIMEOUT_MS" 8000 100 120000)
     :threads (setting env "HTTP_MAX_THREADS" 32 12 256)
     :max-body (setting env "HTTP_MAX_BODY_BYTES" 16384 1 1048576)
     :slow-db-ms (setting env "SLOW_DB_MS" 200 1 60000)
     :window (setting env "METRICS_WINDOW" 1024 1 16384)
     :report-every (setting env "METRICS_LOG_EVERY" 100 1 100000)}))
