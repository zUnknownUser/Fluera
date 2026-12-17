(ns app.infrastructure.observability.events
  (:require [jsonista.core :as json])
  (:import [java.time Instant]))

(defn log!
  "Um objeto por linha. O chamador fornece somente campos técnicos autorizados."
  [fields]
  ;; Uma escrita completa impede que threads do Jetty misturem duas linhas.
  (let [line (str (json/write-value-as-string (assoc fields :timestamp (str (Instant/now)))) "\n")]
    (locking *out*
      (.write ^java.io.Writer *out* ^String line)
      (.flush ^java.io.Writer *out*))))
