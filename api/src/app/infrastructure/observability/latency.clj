(ns app.infrastructure.observability.latency
  (:import [java.util ArrayDeque]))

(defn percentiles
  "Nearest rank, em milissegundos. Não inventa percentis para uma janela vazia."
  [measurements]
  (let [sorted (vec (sort measurements))
        n (count sorted)
        rank (fn [p] (nth sorted (dec (long (Math/ceil (* n p))))))]
    (when (pos? n)
      {:samples n :p50 (rank 0.50) :p95 (rank 0.95) :p99 (rank 0.99)})))

(defn- summarize [samples]
  (let [db-samples (filterv :dbMs samples)]
    (cond-> {:requestMs (percentiles (map :durationMs samples))
             :processingMs (percentiles (map :processingMs samples))
             :errors (count (filter #(>= (:status %) 400) samples))}
      (seq db-samples)
      (assoc :dbMs (percentiles (map :dbMs db-samples))
             :poolWaitMs (percentiles (map :poolWaitMs db-samples))
             :queryMs (percentiles (map :queryMs db-samples))))))

(defn recorder
  "Uma janela por rota cadastrada. Copia as amostras sob lock apenas na
   emissão periódica. A ordenação e o log acontecem fora da seção crítica."
  [routes {:keys [window report-every]} emit!]
  (let [buckets (into {} (for [route routes]
                           [route [(ArrayDeque. (int window)) (volatile! 0)]]))]
    (fn [{:keys [route] :as sample}]
      (when-let [[^ArrayDeque queue counter] (get buckets route)]
        (let [snapshot (locking queue
                         (when (= (.size queue) window) (.removeFirst queue))
                         (.addLast queue (dissoc sample :requestId :pool))
                         (when (zero? (mod (vswap! counter inc) report-every))
                           (vec queue)))]
          (when snapshot
            (emit! (merge {:event "http.latency" :route route}
                          (summarize snapshot)))))))))
