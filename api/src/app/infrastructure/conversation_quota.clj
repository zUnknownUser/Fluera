(ns app.infrastructure.conversation-quota)

(defn- reserve! [state uid now]
  (let [minute (quot now 60)
        day (quot now 86400)
        {:keys [active daily uses]} @state
        daily (if (= day (:day @state)) daily 0)
        uses (if (= minute (:minute @state)) uses {})]
    (when (and (< daily 500)
               (< (reduce + (vals uses)) 60)
               (< (get uses uid 0) 12)
               (< (count active) 4)
               (not (contains? active uid)))
      (vreset! state {:active (conj active uid)
                      :day day :daily (inc daily)
                      :minute minute :uses (update uses uid (fnil inc 0))})
      true)))

(defn limit
  "Janelas UTC fixas por processo. A tentativa consome cota mesmo se o provedor falhar."
  [assess! epoch-seconds]
  (let [state (volatile! {:active #{}})]
    (fn [uid payload]
      (if (locking state (reserve! state uid (epoch-seconds)))
        ;; O bloqueio termina antes de iniciar I/O.
        (try
          (assess! payload)
          (finally
            (locking state (vswap! state update :active disj uid))))
        :rate-limited))))
