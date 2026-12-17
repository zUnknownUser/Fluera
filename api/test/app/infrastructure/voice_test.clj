(ns app.infrastructure.voice-test
  (:require [app.config.environment :as env]
            [app.infrastructure.http.routes :as routes]
            [app.infrastructure.openai :as openai]
            [app.infrastructure.elevenlabs :as elevenlabs]
            [app.infrastructure.wav :as wav]
            [clojure.java.io :as io]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json])
  (:import [java.io ByteArrayInputStream]
           [java.net.http HttpRequest]
           [java.nio ByteBuffer ByteOrder]
           [java.util.concurrent Flow$Subscription]))

(def path "/v1/conversation/voice")
(def operation (get-in (json/read-value (io/resource "openapi.json")) ["paths" path "post"]))
(def example (get-in operation ["requestBody" "content" "application/json" "example"]))
(def script (get example "text"))
(def pcm (byte-array [1 2 3 4]))
(def sample (wav/encode pcm))

(defn- http [payload]
  {:uri path :request-method :post
   :headers {"authorization" "Bearer synthetic" "content-type" "application/json"}
   :body (ByteArrayInputStream. (json/write-value-as-bytes payload))})

(defn- handler [speak! logs]
  (routes/handler {:options (env/http {})
                   :emit! #(swap! logs conj %)
                   :verify-uid (constantly "local-uid") :speak! speak!}))

(deftest authenticated-binary-contract
  (let [log (atom [])
        calls (atom [])
        call (handler (fn [uid text] (swap! calls conj [uid text]) sample) log)
        ok (call (http example))]
    (is (= [{"FirebaseBearer" []}] (get operation "security")))
    (is (= "binary" (get-in operation ["responses" "200" "content" "audio/wav" "schema" "format"])))
    (is (= 200 (:status ok)))
    (is (= "audio/wav" (get-in ok [:headers "Content-Type"])))
    (is (= "48" (get-in ok [:headers "Content-Length"])))
    (is (= "no-store" (get-in ok [:headers "Cache-Control"])))
    (is (= (seq sample) (seq (:body ok))))
    (is (= 401 (:status (call (update (http example) :headers dissoc "authorization")))))
    (is (= 405 (:status (call (assoc (http example) :request-method :get)))))
    (doseq [bad [{"text" "  "} {"text" nil} {"text" (apply str (repeat 301 "a"))}
                 (assoc example "voice" "other") (assoc example "uid" "other")]]
      (is (= 400 (:status (call (http bad))))))
    (is (= [["local-uid" script]] @calls))
    (is (not (re-find #"Heathrow|local-uid|synthetic" (pr-str @log))))
    (doseq [[result status] [[nil 503] [pcm 503] [:rate-limited 429]]]
      (let [failure ((handler (constantly result) log) (http example))]
        (is (= status (:status failure)))
        (is (= "application/json; charset=utf-8" (get-in failure [:headers "Content-Type"])))
        (is (string? (get (json/read-value (:body failure)) "code")))))))

(deftest canonical-wave
  (let [wave (doto (ByteBuffer/wrap sample) (.order ByteOrder/LITTLE_ENDIAN))]
    (is (= "RIFF" (String. sample 0 4 "US-ASCII")))
    (is (= "WAVEfmt " (String. sample 8 8 "US-ASCII")))
    (is (= "data" (String. sample 36 4 "US-ASCII")))
    (is (= [40 16 24000 48000 4] (mapv #(.getInt wave %) [4 16 24 28 40])))
    (is (= [1 1 2 16] (mapv #(.getShort wave %) [20 22 32 34])))
    (is (wav/valid? (wav/encode (byte-array wav/max-pcm))))
    (is (not (wav/valid? (doto (aclone ^bytes sample) (aset-byte 22 (byte 2))))))
    (doseq [size [0 1 3 (+ 2 wav/max-pcm)]]
      (is (nil? (wav/encode (byte-array size)))))))

(deftest independent-provider-configuration
  (let [voice-env {"ELEVENLABS_API_KEY" "voice-fixture"}
        turn-env {"OPEN_AI_KEY" "turn-fixture"}
        service ((elevenlabs/factory voice-env))]
    (is (nil? (:speak! ((elevenlabs/factory turn-env)))))
    (is (nil? (:speak! ((elevenlabs/factory {"ELEVENLABS_API_KEY" " "})))))
    (is (nil? (:assess! ((openai/factory voice-env)))))
    (is (fn? (:assess! ((openai/factory turn-env)))))
    (is (fn? (:speak! service)))
    (is (not (re-find #"voice-fixture" (pr-str service))))
    (let [^HttpRequest req (#'elevenlabs/request "voice-fixture" script)]
      (is (= "https://api.elevenlabs.io/v1/text-to-speech/k3aBLZ4CYlclaAsNbEhg?output_format=pcm_24000"
             (str (.uri req))))
      (is (= 7 (.getSeconds (.get (.timeout req)))))
      (is (not (.isPresent (.firstValue (.headers req) "Authorization")))))))

(defn- receive [accept? chunks]
  (let [subscriber (#'elevenlabs/subscriber accept?)
        canceled (atom false)
        stream (reify Flow$Subscription
                 (cancel [_] (reset! canceled true))
                 (request [_ _]))]
    (.onSubscribe subscriber stream)
    (doseq [chunk chunks :while (not @canceled)]
      (.onNext subscriber [(ByteBuffer/wrap chunk)]))
    (when-not @canceled (.onComplete subscriber))
    [@canceled (.join (.toCompletableFuture (.getBody subscriber)))]))

(deftest bounded-pcm-stream
  (is (= (seq sample) (seq (second (receive true [(byte-array [1]) (byte-array [2 3 4])])))))
  (is (= [true nil] (receive false [pcm])))
  (is (= [true nil] (receive true [(byte-array wav/max-pcm) pcm])))
  (is (= [false nil] (receive true [(byte-array 3)])))
  (is (= [false nil] (receive true []))))
