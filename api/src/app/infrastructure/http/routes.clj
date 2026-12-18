(ns app.infrastructure.http.routes
  (:require [app.bff.system :as system]
            [app.infrastructure.http.contract :as contract]
            [app.infrastructure.http.account :as account]
            [app.infrastructure.http.authenticated :as authenticated]
            [app.infrastructure.http.middleware :as middleware]
            [app.infrastructure.http.social :as social]
            [app.infrastructure.http.social-voice :as social-voice]
            [app.infrastructure.wav :as wav]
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

(defn- conversation-handler [{:keys [verify-uid assess! emit!]}]
  (authenticated/handler
   verify-uid
   (fn [request uid]
     (let [payload (:payload request)
           assessment (if assess! (assess! uid payload) :not-configured)]
       (if (= :rate-limited assessment)
         (contract/failure request 429)
         (if-let [body (conversation/result payload assessment)]
           (ok body)
           (do
             (emit! {:event "conversation.unavailable" :level "warn" :requestId (:request-id request)
                     :reason (case assessment
                               :not-configured "not_configured"
                               :provider-auth "provider_auth"
                               :provider-limit "provider_limit"
                               :provider-error "provider_error"
                               "invalid_output")})
             (contract/failure request 503))))))))

(defn- voice-handler [{:keys [verify-uid speak! emit!]}]
  (authenticated/handler
   verify-uid
   (fn [request uid]
     (let [audio (if speak! (speak! uid (get-in request [:payload "text"])) :not-configured)]
       (cond
         (= :rate-limited audio) (contract/failure request 429)
         (wav/valid? audio) (ok audio)
         :else
         (do
           (emit! {:event "voice.unavailable" :level "warn" :requestId (:request-id request)
                   :reason (case audio
                             :not-configured "not_configured"
                             :provider-auth "provider_auth"
                             :payment-required "payment_required"
                             :provider-access "provider_access"
                             :voice-not-found "voice_not_found"
                             :provider-limit "provider_limit"
                             :provider-error "provider_error"
                             "invalid_audio")})
           (contract/failure request 503)))))))

(defn handler [{:keys [probe! pool-stats] :as dependencies}]
  (let [account-handler (account/handler dependencies)
        social-handler (social/handler (:verify-uid dependencies))
        social-voice-handler (social-voice/handler (:verify-uid dependencies)
                            (or (:social-voice-config dependencies)
                                {:url (System/getenv "LIVEKIT_URL") :key (System/getenv "LIVEKIT_API_KEY")
                                 :secret (System/getenv "LIVEKIT_API_SECRET")}))
        router (ring/router
                [["/v1/account" {:get account-handler :post account-handler :put account-handler :delete account-handler}]
                 ["/v1/conversation/turn" {:post (conversation-handler dependencies)}]
                 ["/v1/conversation/voice" {:post (voice-handler dependencies)}]
                      ["/v1/social/voice" {:post social-voice-handler}]
                 ["/health" {:get (fn [_] (ok (system/health)))}]
                 ["/ready" {:get (ready-handler probe! pool-stats)}]
                 ["/v1/system/info" {:get (fn [_] (ok (system/info)))}]]
                {::ring/default-options-endpoint nil})]
    (let [http-handler (middleware/install (ring/ring-handler router #(contract/failure % 404))
                                           dependencies)]
      (fn [request]
        (if (= "/v1/social/world" (:uri request))
          (social-handler request)
          (http-handler request))))))
