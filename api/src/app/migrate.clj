(ns app.migrate
  (:require [app.infrastructure.database.migrations :as migrations]
            [app.infrastructure.database.pool :as pool]
            [app.infrastructure.observability.events :as events]))

(defn -main [& _]
  (try
    (let [settings (pool/settings (System/getenv))
          result (with-open [ds (pool/open! (assoc settings :maximum 1 :minimum 0))]
                   (migrations/migrate! ds))]
      (events/log! (assoc result :event "db.migration" :level "info")))
    (catch Exception e
      ;; Não incluir mensagens de JDBC ou valores do ambiente nos logs do deploy.
      (events/log! {:event "db.migration" :level "error"
                    :reason (or (:reason (ex-data e))
                                (if (instance? java.sql.SQLException e)
                                  :database-error
                                  :invalid-configuration))})
      (System/exit 1))))
