(ns app.infrastructure.http.social-test
  (:require [clojure.test :refer [deftest is testing]]
            [app.infrastructure.http.social :as social]
            [jsonista.core :as json]
            [ring.websocket :as ws]))

(defn request [token]
  {:request-method :get :uri "/v1/social/world"
   :headers (cond-> {"connection" "Upgrade" "upgrade" "websocket"}
              token (assoc "authorization" (str "Bearer " token)))})

(deftest authorization-and-presence
  (let [handler (social/handler identity)
        sent (atom []) closed (atom [])]
    (is (= 401 (:status (handler (request nil)))))
    (is (= 400 (:status (handler (assoc (request "personA") :query-string "token=x")))))
    (with-redefs [ws/send (fn [socket message] (swap! sent conj [socket (json/read-value message)]))
                  ws/close (fn [socket code reason] (swap! closed conj [socket code reason]))]
      (let [a (::ws/listener (handler (request "personA")))
            b (::ws/listener (handler (request "personB")))
            duplicate (::ws/listener (handler (request "personA")))
            third (::ws/listener (handler (request "personA")))]
        ((:on-open a) :a)
        ((:on-open b) :b)
        (is (= "snapshot" (get (second (first @sent)) "type")))
        (is (= 2 (count (get (second (second @sent)) "players"))))
        (is (not (.contains (pr-str @sent) "personA")))
        (reset! sent [])
        ((:on-message a) :a "{\"type\":\"move\",\"x\":1.2,\"z\":-0.6,\"angle\":0}")
        (is (= :b (ffirst @sent)))
        (is (= 1.2 (get-in (second (first @sent)) ["player" "x"])))
        (reset! sent [])
        ((:on-message a) :a "{\"type\":\"move\",\"x\":100,\"z\":0,\"angle\":0}")
        (is (empty? @sent))
        ((:on-close a) :a 1000 "bye")
        (is (= "leave" (get (second (first @sent)) "type")))
        ((:on-open duplicate) :d)
        ((:on-open third) :e)
        ;; a has left, so two sessions for personA are permitted.
        (is (empty? @closed))
        (let [fourth (::ws/listener (handler (request "personA")))]
          ((:on-open fourth) :f)
          (is (= 1008 (second (first @closed)))))))))
