(ns app.infrastructure.observability.latency-test
  (:require [app.infrastructure.observability.events :as events]
            [app.infrastructure.observability.latency :as latency]
            [clojure.string :as str]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json]))

(deftest concurrent-log-lines
  (let [output (with-out-str
                 (let [jobs (mapv (fn [worker]
                                    (future
                                      (dotimes [i 50]
                                        (events/log! {:event "sample" :worker worker :n i}))))
                                  (range 4))]
                   (run! deref jobs)))
        rows (mapv json/read-value (str/split-lines output))]
    (is (= 200 (count rows)))
    (is (= 200 (count (set (map (juxt #(get % "worker") #(get % "n")) rows)))))))

(deftest nearest-rank
  (is (nil? (latency/percentiles [])))
  (is (= {:samples 100 :p50 50 :p95 95 :p99 99}
         (latency/percentiles (reverse (range 1 101))))))

(deftest bounded-per-route
  (let [logs (atom [])
        record! (latency/recorder ["/ready" "/health"]
                                  {:window 2 :report-every 3}
                                  #(swap! logs conj %))]
    (doseq [route ["/health" "/ready" "/other"] ms [90 10 20]]
      (record! (cond-> {:route route :durationMs ms :processingMs ms
                        :status (if (= 20 ms) 503 200)}
                 (= route "/ready") (assoc :dbMs 9 :poolWaitMs 3 :queryMs 6))))
    (is (= 2 (count @logs)))
    (is (= {:samples 2 :p50 10 :p95 20 :p99 20} (:requestMs (first @logs))))
    (is (= 1 (:errors (first @logs))))
    (is (not (contains? (first @logs) :dbMs)))
    (is (= 6 (get-in @logs [1 :queryMs :p95])))))
