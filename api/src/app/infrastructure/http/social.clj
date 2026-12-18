(ns app.infrastructure.http.social
  (:require [app.infrastructure.http.authenticated :as authenticated]
            [jsonista.core :as json]
            [ring.websocket :as ws])
  (:import [java.util UUID]))

;; Presença efêmera para uma única instância. Identidades nunca são enviadas.
(def ^:private capacity 24)
(defn- transmit! [socket payload]
  (try (ws/send socket (json/write-value-as-string payload))
       (catch Exception _ nil)))
(defn- broadcast! [room payload except]
  (doseq [[socket _] @room :when (not= socket except)]
    (transmit! socket payload)))
(defn- valid-number? [value bound]
  (and (number? value) (Double/isFinite (double value))
       (<= (- bound) (double value) bound)))
(defn- parse-move [message]
  (try
    (when (and (string? message) (<= (count message) 512))
      (let [m (json/read-value message) x (get m "x") z (get m "z") angle (get m "angle")]
        (when (and (map? m) (= "move" (get m "type"))
                   (valid-number? x 4.2) (valid-number? z 4.2) (valid-number? angle 3.15))
          {:x (double x) :z (double z) :angle (double angle)})))
    (catch Exception _ nil)))
(defn- leave! [room socket]
  (locking room
    (when-let [entry (get @room socket)]
      (swap! room dissoc socket)
      (broadcast! room {:type "leave" :id (get-in entry [:player :id])} socket))))
(defn- listener [room uid]
  {:on-open
   (fn [socket]
     (locking room
       (if (or (>= (count @room) capacity)
               (>= (count (filter #(= uid (:uid %)) (vals @room))) 2))
         (ws/close socket 1008 "Room full")
         (let [id (str (UUID/randomUUID))
               player {:id id :x 0.0 :z 0.0 :angle 0.0}]
           (swap! room assoc socket {:uid uid :player player :last-move 0})
           (transmit! socket {:type "snapshot" :self id :players (mapv :player (vals @room))})
           (broadcast! room {:type "player" :player player} socket)))))
   :on-message
   (fn [socket message]
     (when-let [move (parse-move message)]
       (locking room
         (when-let [entry (get @room socket)]
           (let [now (System/nanoTime)]
             (when (>= (- now (:last-move entry)) 60000000)
               (let [player (merge (:player entry) move)]
                 (swap! room assoc socket (assoc entry :player player :last-move now))
                 (broadcast! room {:type "player" :player player} socket))))))))
   :on-close (fn [socket _ _] (leave! room socket))
   :on-error (fn [socket _] (leave! room socket))})

(defn handler [verify-uid]
  (let [room (atom {})
        authorized (authenticated/handler verify-uid
                     (fn [_ uid] {::ws/listener (listener room uid)}))]
    (fn [request]
      (if (and (= :get (:request-method request)) (nil? (:query-string request))
               (ws/upgrade-request? request))
        (let [response (authorized request)]
          (if (ws/websocket-response? response) response
              {:status (:status response) :headers {"Cache-Control" "no-store"} :body ""}))
        {:status 400 :headers {"Cache-Control" "no-store"} :body ""}))))
