(ns app.infrastructure.http.middleware
  (:require [app.infrastructure.http.contract :as contract]
            [app.infrastructure.http.account :as account]
            [app.infrastructure.http.authenticated :as authenticated]
            [app.infrastructure.observability.latency :as latency]
            [app.modules.conversation :as conversation]
            [jsonista.core :as json])
  (:import [java.io InputStream]
           [java.util UUID]))

(defn- body-error [request limit]
  ;; Jetty fornece um stream também em GET. Não confiar apenas em Content-Length.
  (let [raw (get-in request [:headers "content-length"])
        size (when raw (parse-long raw))]
    (cond
      (and raw (or (nil? size) (neg? size))) 400
      (and size (> size limit)) 413
      (and size (pos? size)) 400
      ;; Não alocar um buffer para um GET sem corpo. Se houver um byte,
      ;; consumir no máximo mais 'limit' e distinguir 400 de 413.
      (:body request)
      (let [^InputStream stream (:body request)]
        (when-not (= -1 (.read stream))
          (if (= (alength (.readNBytes stream (int limit))) limit) 413 400))))))

(def ^:private authenticated-routes
  {"/v1/account" {:methods #{:get :post :put :delete} :allow "GET, POST, PUT, DELETE"
                  :valid? account/valid-request?}
   "/v1/conversation/turn" {:methods #{:post} :allow "POST"
                            :valid? conversation/valid-request?}
   "/v1/social/voice" {:methods #{:post} :allow "POST" :valid? #(= {} %)}
   "/v1/conversation/voice" {:methods #{:post} :allow "POST"
                             :valid? conversation/valid-voice-request?}})

(defn wrap-input [handler limit]
  (fn [request]
    (if-let [route (authenticated-routes (:uri request))]
      (let [prepared (authenticated/prepare request limit body-error route)]
        (if-let [error (:error prepared)]
          (contract/failure request error)
          (handler (:request prepared))))
      (if-let [error (body-error request limit)]
        (contract/failure request error)
        (cond
          (not (contains? contract/validators (:uri request))) (contract/failure request 404)
          (not= :get (:request-method request)) (contract/failure request 405)
          (not (contract/valid-request? request)) (contract/failure request 400)
          :else (handler request))))))

(defn- encode [request {:keys [status body] :as response}]
  (when-not (contract/valid-response? request response)
    (throw (ex-info "Contrato de saída inválido" {})))
  (let [audio? (and (= status 200) (= "/v1/conversation/voice" (:uri request)))]
    {:status status
     :headers (cond-> {"Content-Type" (if audio? "audio/wav" "application/json; charset=utf-8")
                       "Cache-Control" "no-store"
                       "X-Request-Id" (:request-id request)}
                audio? (assoc "Content-Length" (str (alength ^bytes body)))
                (= status 405) (assoc "Allow" (get-in authenticated-routes [(:uri request) :allow] "GET")))
     :body (if audio? body (json/write-value-as-string body))}))

(defn wrap-output [handler emit!]
  (fn [request]
    (try
      (encode request (handler request))
      (catch Exception e
        ;; Não copiar URL, texto de exceção, credenciais, cabeçalhos ou SQL.
        (emit! {:event "http.error" :level "error" :requestId (:request-id request)
                :exception (.getSimpleName (class e))})
        (encode request (contract/failure request 500))))))

(defn- millis [ns] (/ (double ns) 1e6))

(defn wrap-observation [handler {:keys [emit! options nano-time new-id]}]
  (let [record! (latency/recorder (conj (keys contract/validators) "unmatched") options emit!)]
    (fn [request]
      (let [start (nano-time)
            client-id (get-in request [:headers "x-request-id"])
            id (if (contract/valid-request-id? client-id) client-id (new-id))
            db (volatile! nil)
            response (handler (assoc request :request-id id :db-measurement db))
            total (millis (- (nano-time) start))
            route (if (contains? contract/validators (:uri request)) (:uri request) "unmatched")
            sample (merge {:event "http.request" :route route :requestId id
                           :status (:status response) :durationMs total
                           :processingMs (max 0.0 (- total (:dbMs @db 0.0)))}
                          @db)]
        (when (and @db (>= (:queryMs @db) (:slow-db-ms options)))
          (emit! {:event "db.slow" :level "warn" :requestId id
                  :operation "readiness" :queryMs (:queryMs @db)}))
        (emit! sample)
        (record! sample)
        response))))

(defn install [handler {:keys [emit! options] :as dependencies}]
  (let [deps (merge {:nano-time #(System/nanoTime) :new-id #(str (UUID/randomUUID))}
                    dependencies)]
    (-> handler
        (wrap-input (:max-body options))
        (wrap-output emit!)
        (wrap-observation deps))))
