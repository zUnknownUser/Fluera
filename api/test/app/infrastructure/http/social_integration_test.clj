(ns app.infrastructure.http.social-integration-test
  (:require [clojure.test :refer [deftest is]]
            [app.infrastructure.http.routes :as routes]
            [app.config.environment :as env]
            [jsonista.core :as json]
            [ring.adapter.jetty :as jetty])
  (:import [java.net URI]
           [java.net.http HttpClient WebSocket$Listener]
           [java.util.concurrent LinkedBlockingQueue TimeUnit CompletionException]))

(defn- listener [queue]
  (let [buffer (StringBuilder.)]
    (reify WebSocket$Listener
      (onOpen [_ socket] (.request socket 1))
      (onText [_ socket data last?]
        (.append buffer ^CharSequence data)
        (when last? (.offer queue (.toString buffer)) (.setLength buffer 0))
        (.request socket 1)
        nil))))
(defn- connect [client uri token queue]
  (let [builder (.newWebSocketBuilder client)]
    (when token (.header builder "Authorization" (str "Bearer " token)))
    (.join (.buildAsync builder uri (listener queue)))))
(defn- event [queue]
  (some-> (.poll queue 5 TimeUnit/SECONDS) json/read-value))

(deftest real-websocket-presence
  (let [handler (routes/handler {:options (env/http {}) :verify-uid identity :emit! (fn [_])})
        server (jetty/run-jetty handler {:port 0 :host "127.0.0.1" :join? false})
        port (.getLocalPort (first (.getConnectors server)))
        uri (URI/create (str "ws://127.0.0.1:" port "/v1/social/world"))
        client (HttpClient/newHttpClient)
        qa (LinkedBlockingQueue.) qb (LinkedBlockingQueue.)]
    (try
      (is (thrown? CompletionException (connect client uri nil (LinkedBlockingQueue.))))
      (let [a (connect client uri "personA" qa)]
        (is (= "snapshot" (get (event qa) "type")))
        (let [b (connect client uri "personB" qb)]
          (is (= 2 (count (get (event qb) "players"))))
          (is (= "player" (get (event qa) "type")))
          (.join (.sendText a "{\"type\":\"move\",\"x\":1.2,\"z\":-0.6,\"angle\":0}" true))
          (let [update (event qb)]
            (is (= "player" (get update "type")))
            (is (= 1.2 (get-in update ["player" "x"]))))
          (.join (.sendClose a 1000 "bye"))
          (is (= "leave" (get (event qb) "type")))
          (.join (.sendClose b 1000 "bye"))))
      (finally (.stop server)))))
