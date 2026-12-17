(ns app.infrastructure.elevenlabs
  (:require [app.infrastructure.conversation-quota :as quota]
            [app.infrastructure.wav :as wav]
            [clojure.string :as str]
            [jsonista.core :as json])
  (:import [java.io ByteArrayOutputStream]
           [java.lang AutoCloseable]
           [java.net URI]
           [java.net.http HttpClient HttpClient$Redirect HttpRequest HttpRequest$BodyPublishers
            HttpResponse HttpResponse$BodyHandler HttpResponse$BodySubscriber HttpResponse$ResponseInfo]
           [java.nio ByteBuffer]
           [java.time Duration Instant]
           [java.util.concurrent CompletableFuture Flow$Subscription TimeUnit]))

(def ^:private origin (URI. "https://api.elevenlabs.io"))
(def ^:private lucy-path "/v1/text-to-speech/k3aBLZ4CYlclaAsNbEhg?output_format=pcm_24000")

(defn- request [key text]
  (let [body {:text text :model_id "eleven_flash_v2_5" :language_code "en"
              :voice_settings {:stability 0.48 :similarity_boost 0.8
                               :use_speaker_boost true :speed 0.96}}]
    (-> (HttpRequest/newBuilder (.resolve ^URI origin lucy-path))
        (.timeout (Duration/ofSeconds 7))
        (.header "Content-Type" "application/json")
        (.header "xi-api-key" key)
        (.POST (HttpRequest$BodyPublishers/ofByteArray (json/write-value-as-bytes body)))
        (.build))))

(defn- pcm-response? [^HttpResponse$ResponseInfo info]
  (let [headers (.headers info)
        content-type (-> (.orElse (.firstValue headers "Content-Type") "")
                         (str/split #";" 2) first str/trim str/lower-case)
        size (.orElse (.firstValueAsLong headers "Content-Length") -1)]
    (and (= 200 (.statusCode info))
         (#{"audio/pcm" "audio/x-pcm" "audio/raw" "audio/l16" "audio/s16le"
            "application/octet-stream"} content-type)
         (or (= size -1) (and (even? size) (<= 2 size wav/max-pcm))))))

(defn- subscriber [accept?]
  ;; Limitar também respostas em blocos, sem alocar todo o corpo antes de conferir seu tamanho.
  (let [result (CompletableFuture.)
        subscription (volatile! nil)
        pcm (ByteArrayOutputStream.)
        reject! (fn []
                  (.cancel ^Flow$Subscription @subscription)
                  (.complete result nil))]
    (reify HttpResponse$BodySubscriber
      (getBody [_] result)
      (onSubscribe [_ stream]
        (vreset! subscription stream)
        (if accept? (.request ^Flow$Subscription stream 1) (reject!)))
      (onNext [_ chunks]
        (let [size (reduce + (map #(.remaining ^ByteBuffer %) chunks))]
          (if (> (+ (.size pcm) size) wav/max-pcm)
            (reject!)
            (do
              (doseq [^ByteBuffer chunk chunks]
                (let [data (byte-array (.remaining chunk))]
                  (.get chunk data)
                  (.writeBytes pcm data)))
              (.request ^Flow$Subscription @subscription 1)))))
      (onError [_ _] (.complete result nil))
      (onComplete [_] (.complete result (wav/encode (.toByteArray pcm)))))))

(def ^:private handler
  (reify HttpResponse$BodyHandler
    (apply [_ info] (subscriber (pcm-response? info)))))

(defn- synthesize! [^HttpClient client key text]
  (try
    (let [pending (.sendAsync client (request key text) handler)]
      (try
        ;; Só transportar a categoria do erro. A mensagem do provedor pode
        ;; conter dados da conta ou a fala enviada.
        (let [^HttpResponse response (.get pending 7 TimeUnit/SECONDS)]
          (case (.statusCode response)
            200 (or (.body response) :invalid-audio)
            401 :provider-auth
            402 :payment-required
            403 :provider-access
            404 :voice-not-found
            429 :provider-limit
            :provider-error))
        (finally (.cancel pending true))))
    (catch InterruptedException _
      (.interrupt (Thread/currentThread))
      :provider-error)
    ;; Não propagar erros do provedor que possam incluir o texto ou a credencial.
    (catch Exception _ :provider-error)))

(defn- service [key]
  (let [http (delay (-> (HttpClient/newBuilder)
                        (.followRedirects HttpClient$Redirect/NEVER)
                        (.connectTimeout (Duration/ofSeconds 2))
                        (.build)))]
    {:speak! (when key
               (quota/limit #(synthesize! @http key %) #(.getEpochSecond (Instant/now))))
     :close! (fn []
               (when (and (realized? http) (instance? AutoCloseable @http))
                 (.close ^AutoCloseable @http)))}))

(defn factory [env]
  (let [key (not-empty (str/trim (get env "ELEVENLABS_API_KEY" "")))]
    #(service key)))
