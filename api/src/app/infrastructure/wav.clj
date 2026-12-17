(ns app.infrastructure.wav
  (:import [java.nio ByteBuffer ByteOrder]
           [java.util Arrays]))

(def ^:private header-size 44)
(def max-pcm (- (* 1536 1024) header-size))

(defn- header [size]
  (-> (ByteBuffer/allocate header-size)
      (.order ByteOrder/LITTLE_ENDIAN)
      (.put (.getBytes "RIFF" "US-ASCII"))
      (.putInt (+ 36 size))
      (.put (.getBytes "WAVEfmt " "US-ASCII"))
      (.putInt 16)
      (.putShort (short 1)) ; PCM
      (.putShort (short 1)) ; mono
      (.putInt 24000)
      (.putInt 48000)
      (.putShort (short 2))
      (.putShort (short 16))
      (.put (.getBytes "data" "US-ASCII"))
      (.putInt size)
      .array))

(defn encode [^bytes pcm]
  (let [size (alength pcm)]
    (when (and (<= 2 size max-pcm) (even? size))
      (-> (ByteBuffer/allocate (+ header-size size))
          (.put ^bytes (header size))
          (.put pcm)
          .array))))

(defn valid? [audio]
  (and (bytes? audio)
       (let [size (- (alength ^bytes audio) header-size)]
         (and (<= 2 size max-pcm) (even? size)
              (Arrays/equals ^bytes audio 0 header-size ^bytes (header size) 0 header-size)))))
