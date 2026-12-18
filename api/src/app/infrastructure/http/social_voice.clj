(ns app.infrastructure.http.social-voice
  (:require [app.infrastructure.http.authenticated :as authenticated]
            [app.infrastructure.http.contract :as contract]
            [clojure.string :as str]
            [jsonista.core :as json])
  (:import [java.net URI]
           [java.nio.charset StandardCharsets]
           [java.util Base64 UUID]
           [javax.crypto Mac]
           [javax.crypto.spec SecretKeySpec]))

(def ^:private room "fluera-social-plaza")
(defn- configured? [{:keys [url key secret]}]
  (try
    (let [u (URI. (or url ""))]
      (and (= "wss" (.getScheme u)) (some? (.getHost u))
           (nil? (.getUserInfo u)) (nil? (.getQuery u)) (nil? (.getFragment u))
           (not (str/blank? key)) (not (str/blank? secret))))
    (catch Exception _ false)))

(defn- b64 [bytes]
  (.encodeToString (.withoutPadding (Base64/getUrlEncoder)) bytes))
(defn- utf8 [s] (.getBytes ^String s StandardCharsets/UTF_8))

(defn- issue-token [{:keys [key secret]} now]
  (let [header (b64 (utf8 (json/write-value-as-string {:alg "HS256" :typ "JWT"})))
        claims {:iss key :sub (str (UUID/randomUUID)) :nbf (- now 5) :exp (+ now 600)
                :video {:roomJoin true :room room :canSubscribe true :canPublish true
                        :canPublishData false :canPublishSources ["microphone"]}}
        payload (b64 (utf8 (json/write-value-as-string claims)))
        data (str header "." payload)
        mac (Mac/getInstance "HmacSHA256")]
    (.init mac (SecretKeySpec. (utf8 secret) "HmacSHA256"))
    (str data "." (b64 (.doFinal mac (utf8 data))))))

(defn handler [verify-uid config]
  (let [attempts (atom {})
        allow? (fn [uid now]
                 (locking attempts
                   (swap! attempts #(into {} (filter (fn [[_ ts]] (< (- now ts) 10000)) %)))
                   (if (contains? @attempts uid) false
                       (do (swap! attempts assoc uid now) true))))]
    (authenticated/handler
     verify-uid
     (fn [request uid]
       (cond
         (not (configured? config)) (contract/failure request 503)
         (not (allow? uid (System/currentTimeMillis))) (contract/failure request 429)
         :else {:status 200 :body {:url (:url config)
                                  :token (issue-token config (quot (System/currentTimeMillis) 1000))}})))))
