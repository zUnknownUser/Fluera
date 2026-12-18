(ns app.runner
  (:require [clojure.test :as test]))

(def unit
  '[app.infrastructure.database.pool-test
    app.infrastructure.firebase-test
    app.infrastructure.http.routes-test
    app.infrastructure.http.social-test
    app.infrastructure.http.social-voice-test
    app.infrastructure.http.social-integration-test
    app.infrastructure.conversation-test
    app.infrastructure.voice-test
    app.infrastructure.observability.latency-test
    app.system-test])

(def integration
  '[app.infrastructure.database.integration-test
    app.server-integration-test])

(defn -main [& args]
  (let [suite (case (vec args)
                [] unit
                ["integration"] integration
                (throw (ex-info "Suíte inválida" {})))
        result (try
                 (apply require suite)
                 (apply test/run-tests suite)
                 (finally (shutdown-agents)))]
    (when-not (and (pos? (:test result)) (test/successful? result))
      (System/exit 1))))
