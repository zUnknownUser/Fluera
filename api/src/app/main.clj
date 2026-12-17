(ns app.main
  (:require [app.infrastructure.observability.events :as events]
            [app.system :as system]))

(defn- serve! [configuration]
  (let [instance (system/start! configuration)
        stop! (fn []
                (try
                  (system/halt! instance)
                  (events/log! {:event "system.stopped"})
                  (catch Exception _
                    (events/log! {:event "system.stop_failed" :level "error"}))))
        hook (Thread. ^Runnable stop! "fluera-shutdown")]
    (try
      (.addShutdownHook (Runtime/getRuntime) hook)
      (catch Exception e
        (stop!)
        (throw e)))
    (events/log! {:event "system.started" :port (system/port instance)})))

(defn -main [& _]
  (try
    (serve! (system/config (System/getenv)))
    (catch Exception e
      ;; Exceções do Integrant podem incluir a árvore inteira em ex-data.
      (events/log! (cond-> {:event "system.start_failed" :level "error"
                            :exception (.getSimpleName (class e))}
                     (:field (ex-data e)) (assoc :field (:field (ex-data e)))
                     (:key (ex-data e)) (assoc :component (name (:key (ex-data e))))))
      (System/exit 1))))
