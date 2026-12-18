(ns app.infrastructure.http.social-voice-test
  (:require [clojure.test :refer [deftest is]]
            [clojure.string :as str]
            [jsonista.core :as json]
            [app.infrastructure.http.social-voice :as voice])
  (:import [java.nio.charset StandardCharsets]
           [java.util Base64]
           [javax.crypto Mac]
           [javax.crypto.spec SecretKeySpec]))

(def config {:url "wss://voice.example.org" :key "test-key" :secret "test-secret"})
(defn req [token] {:request-id "test-id" :headers (if token {"authorization" (str "Bearer " token)} {})})
(defn decode [s] (String. (.decode (Base64/getUrlDecoder) ^String s) StandardCharsets/UTF_8))
(defn signature [s]
  (let [m (Mac/getInstance "HmacSHA256")]
    (.init m (SecretKeySpec. (.getBytes "test-secret" StandardCharsets/UTF_8) "HmacSHA256"))
    (.encodeToString (.withoutPadding (Base64/getUrlEncoder)) (.doFinal m (.getBytes ^String s StandardCharsets/UTF_8)))))

(deftest scoped-voice-ticket
  (let [handler (voice/handler identity config)]
    (is (= 401 (:status (handler (req nil)))))
    (let [response (handler (req "personA"))
          [header payload sig] (str/split (get-in response [:body :token]) #"\.")
          claims (json/read-value (decode payload))
          grant (get claims "video")
          now (quot (System/currentTimeMillis) 1000)]
      (is (= 200 (:status response)))
      (is (= "wss://voice.example.org" (get-in response [:body :url])))
      (is (= sig (signature (str header "." payload))))
      (is (= "HS256" (get (json/read-value (decode header)) "alg")))
      (is (= "test-key" (get claims "iss")))
      (is (not= "personA" (get claims "sub")))
      (is (<= now (get claims "exp") (+ now 600)))
      (is (= "fluera-social-plaza" (get grant "room")))
      (is (true? (get grant "roomJoin")))
      (is (true? (get grant "canSubscribe")))
      (is (= ["microphone"] (get grant "canPublishSources")))
      (is (false? (get grant "canPublishData")))
      (is (= 429 (:status (handler (req "personA")))))
      (is (= 200 (:status (handler (req "personB"))))))))

(deftest unavailable-without-secure-config
  (doseq [bad [{} (assoc config :url "ws://voice.example.org")
               (assoc config :url "wss://user:pass@voice.example.org")
               (assoc config :secret "")]]
    (is (= 503 (:status ((voice/handler identity bad) (req "personA")))))))
