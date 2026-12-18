(ns app.infrastructure.http.contract
  (:require [app.modules.conversation :as conversation]
            [app.infrastructure.wav :as wav]
            [malli.core :as m]))

;; Validadores construídos uma vez, fora do caminho de cada requisição.
;; \z exige o fim absoluto, inclusive antes de repassar o valor ao cabeçalho.
(def request-id-pattern #"\A[a-zA-Z0-9._-]{1,64}\z")
(def valid-request-id? (m/validator [:re request-id-pattern]))

(def valid-request?
  (m/validator [:map
                [:request-method [:= :get]]
                [:query-string {:optional true} [:maybe [:= ""]]]
                [:request-id [:re request-id-pattern]]]))

(def validators
  {"/health" (m/validator [:map {:closed true} [:status [:= "ok"]]])
   "/ready" (m/validator [:map {:closed true} [:status [:= "ready"]]])
   "/v1/system/info" (m/validator [:map {:closed true} [:apiVersion [:= "v1"]]])
   "/v1/account" (m/validator [:map {:closed true} [:firebaseUid string?] [:displayName string?]])
   "/v1/conversation/turn" conversation/valid-response?
   "/v1/social/voice" (m/validator [:map {:closed true} [:url string?] [:token string?]])
   "/v1/conversation/voice" wav/valid?})

(def errors
  {400 "invalid_request"
   401 "unauthenticated"
   404 "not_found"
   405 "method_not_allowed"
   413 "payload_too_large"
   429 "rate_limited"
   500 "internal_error"
   503 "not_ready"})

(def valid-error?
  (m/validator [:map {:closed true}
                [:code (into [:enum] (vals errors))]
                [:requestId [:re request-id-pattern]]]))

(defn failure [request status]
  {:status status :body {:code (errors status) :requestId (:request-id request)}})

(defn valid-response? [{:keys [uri request-id]} {:keys [status body]}]
  (if (= status 200)
    (when-let [validate (validators uri)] (validate body))
    (and (valid-error? body)
         (= request-id (:requestId body))
         (= (errors status) (:code body)))))
