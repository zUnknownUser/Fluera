(ns app.system
  (:require [app.config.environment :as environment]
            [app.infrastructure.database.pool :as pool]
            [app.infrastructure.elevenlabs :as elevenlabs]
            [app.infrastructure.firebase :as firebase]
            [app.infrastructure.http.routes :as routes]
            [app.infrastructure.observability.events :as events]
            [app.infrastructure.openai :as openai]
            [integrant.core :as ig]
            [ring.adapter.jetty :as jetty])
  (:import [org.eclipse.jetty.server Server ServerConnector]))

(defn config [env]
  (let [http (environment/http env)]
    {::pool (pool/settings env)
     ::auth {:project-id (get env "FIREBASE_PROJECT_ID")}
     ::conversation (openai/factory env)
     ::voice (elevenlabs/factory env)
     ::handler {:pool (ig/ref ::pool) :auth (ig/ref ::auth)
                :conversation (ig/ref ::conversation) :voice (ig/ref ::voice)
                :options http :emit! events/log!}
     ::server {:handler (ig/ref ::handler) :options http}}))

(defmethod ig/init-key ::pool [_ options] (pool/open! options))
(defmethod ig/halt-key! ::pool [_ pool] (pool/close! pool))

(defmethod ig/init-key ::auth [_ {:keys [project-id]}] (firebase/service project-id))
(defmethod ig/halt-key! ::auth [_ service] ((:close! service)))

(defmethod ig/init-key ::conversation [_ create!] (create!))
(defmethod ig/halt-key! ::conversation [_ service] ((:close! service)))

(defmethod ig/init-key ::voice [_ create!] (create!))
(defmethod ig/halt-key! ::voice [_ service] ((:close! service)))

(defmethod ig/init-key ::handler [_ {:keys [pool auth conversation voice options emit!]}]
  (routes/handler {:data-source pool :verify-uid (:verify-uid auth)
                   :assess! (:assess! conversation)
                   :speak! (:speak! voice)
                   :probe! #(pool/probe pool)
                   :pool-stats #(pool/stats pool)
                   :emit! emit!
                   :options options}))

(defmethod ig/init-key ::server [_ {:keys [handler options]}]
  (let [{:keys [host port threads idle-ms stop-ms]} options]
    (jetty/run-jetty
     handler
     {:host host :port (int port) :join? false
      :min-threads 4 :max-threads (int threads)
      :acceptor-threads 1 :selector-threads 1
      :max-idle-time idle-ms :request-header-size 8192
      :send-server-version? false
      :configurator (fn [^Server server] (.setStopTimeout server (long stop-ms)))})))

(defmethod ig/halt-key! ::server [_ ^Server server]
  (.stop server))

(defn port [system]
  (.getLocalPort ^ServerConnector (first (.getConnectors ^Server (::server system)))))

(defn halt! [system]
  (try
    (ig/halt! system)
    (catch Exception e
      ;; Mesmo se a drenagem HTTP falhar, liberar as conexões do processo.
      (when-let [ds (::pool system)] (pool/close! ds))
      (throw e))))

(defn start! [configuration]
  (try
    (ig/init configuration)
    (catch Exception e
      (when-let [partial (:system (ex-data e))]
        (when (seq partial) (halt! partial)))
      (throw e))))
