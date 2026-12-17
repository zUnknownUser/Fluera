(ns app.infrastructure.http.routes
  (:require [app.bff.system :as system]
            [app.infrastructure.http.contract :as contract]
            [app.infrastructure.http.account :as account]
            [app.infrastructure.http.authenticated :as authenticated]
            [app.infrastructure.http.middleware :as middleware]
            [app.modules.conversation :as conversation]
            [reitit.ring :as ring]))

(defn- ok [body] {:status 200 :body body})

(defn- ready-handler [probe! pool-stats]
  (fn [request]
    (let [{:keys [available? acquire-ms query-ms]} (probe!)]
      (vreset! (:db-measurement request)
               {:dbMs (+ acquire-ms query-ms) :poolWaitMs acquire-ms
                :queryMs query-ms :pool (pool-stats)})
      (if-let [body (system/readiness available?)]
        (ok body)
        (contract/failure request 503)))))

(defn- conversation-handler [{:keys [verify-uid assess!]}]
  (authenticated/handler
   verify-uid
   (fn [request uid]
     (let [payload (:payload request)
           assessment (when assess! (assess! uid payload))]
       (if (= :rate-limited assessment)
         (contract/failure request 429)
         (if-let [body (conversation/result payload assessment)]
           (ok body)
           (contract/failure request 503)))))))

(defn handler [{:keys [probe! pool-stats] :as dependencies}]
  (let [account-handler (account/handler dependencies)
        router (ring/router
                [["/v1/account" {:get account-handler :post account-handler :put account-handler :delete account-handler}]
                 ["/v1/conversation/turn" {:post (conversation-handler dependencies)}]
                 ["/health" {:get (fn [_] (ok (system/health)))}]
                 ["/ready" {:get (ready-handler probe! pool-stats)}]
                 ["/v1/system/info" {:get (fn [_] (ok (system/info)))}]]
                {::ring/default-options-endpoint nil})]
    (middleware/install (ring/ring-handler router #(contract/failure % 404))
                        dependencies)))
