(ns app.infrastructure.conversation-test
  (:require [app.config.environment :as env]
            [app.infrastructure.conversation-quota :as quota]
            [app.infrastructure.http.routes :as routes]
            [app.infrastructure.openai :as openai]
            [app.modules.conversation :as conversation]
            [clojure.java.io :as io]
            [clojure.string :as str]
            [clojure.test :refer [deftest is]]
            [jsonista.core :as json])
  (:import [java.io ByteArrayInputStream]))

(def path "/v1/conversation/turn")
(def operations (get-in (json/read-value (io/resource "openapi.json")) ["paths" path]))
(def request (get-in operations ["post" "requestBody" "content" "application/json" "example"]))
(def reply (get-in operations ["post" "responses" "200" "content" "application/json" "example"]))
(def assessment (dissoc reply "completed"))

(defn- http [payload]
  {:uri path :request-method :post
   :headers {"authorization" "Bearer valid" "content-type" "application/json; charset=utf-8"}
   :body (ByteArrayInputStream. (json/write-value-as-bytes payload))})

(defn- handler [logs assess!]
  (routes/handler {:options (env/http {}) :emit! #(swap! logs conj %)
                   :verify-uid (fn [token]
                                 (case token
                                   "valid" "private-uid"
                                   "down" (throw (Exception. "unavailable"))
                                   (throw (ex-info "invalid" {:reason :unauthenticated}))))
                   :assess! assess!}))

(deftest example-and-identity
  (let [logs (atom [])
        calls (atom [])
        call (handler logs (fn [uid data] (swap! calls conj [uid data]) assessment))
        success (call (http request))]
    (is (= ["post"] (keys operations)))
    (is (= [{"FirebaseBearer" []}] (get-in operations ["post" "security"])))
    (is (= 200 (:status success)))
    (is (= reply (json/read-value (:body success))))
    (is (= "no-store" (get-in success [:headers "Cache-Control"])))
    (is (= 401 (:status (call (update (http request) :headers dissoc "authorization")))))
    (doseq [[auth status] [["Bearer invalid" 401] ["Bearer down" 503] ["Basic valid" 401]]]
      (is (= status (:status (call (assoc-in (http request) [:headers "authorization"] auth))))))
    (is (= [["private-uid" request]] @calls))
    (is (not (re-find #"private-uid|Bearer|Edinburgh|Heathrow" (pr-str @logs))))))

(deftest input-boundaries
  (let [call (handler (atom []) (fn [_ _] (is false "Entrada inválida chegou ao provedor")))
        wrong-method (call (assoc (http request) :request-method :get))
        text #(apply str (repeat % "🛫"))
        change #(assoc-in request ["turns" 0 %1] %2)]
    (is (= 405 (:status wrong-method)))
    (is (= "POST" (get-in wrong-method [:headers "Allow"])))
    (is (= 400 (:status (call (assoc (http request) :query-string "debug=true")))))
    (is (= 400 (:status (call (assoc-in (http request) [:headers "content-type"] "text/plain")))))
    (doseq [payload [(assoc request "scenario" "other")
                     (assoc request "variant" "other")
                     (assoc request "turns" [])
                     (assoc request "turns" (vec (repeat 11 (get-in request ["turns" 0]))))
                     (assoc request "firebaseUid" "other")
                     (change "key" "other") (change "learner" nil) (change "learner" "\n ")
                     (change "learner" (str "before" \u0000)) (change "maya" (text 301))
                     (change "learner" (text 501)) (change "help" -1)
                     (change "help" 0.5) (change "help" 4)]]
      (is (= 400 (:status (call (http payload))))))
    (doseq [invalid ["{broken" (str (json/write-value-as-string request) "{}")]]
      (is (= 400 (:status (call (assoc (http request) :body (ByteArrayInputStream. (.getBytes invalid "UTF-8"))))))))
    (is (= 413 (:status (call (assoc-in (http request) [:headers "content-length"] "16385")))))
    (is (= 413 (:status (call (http (change "learner" (text 5000)))))))
    (is (conversation/valid-request? (change "learner" (text 500))))
    (is (conversation/valid-request? (change "maya" (text 300))))
    (is (conversation/valid-request? (change "help" 3)))))

(deftest assessment-boundaries
  (let [assess #(conversation/result request %)
        all (assoc assessment "skills" ["explain" "deadline" "confirm"])]
    (is (true? (get (assess all) "completed")))
    (is (false? (get (assess assessment) "completed")))
    (doseq [bad [(assoc-in all ["feedback" "index"] 1)
                 (assoc-in all ["feedback" "index"] -1)
                 (assoc-in all ["feedback" "index"] 0.5)
                 (assoc-in all ["feedback" "alternative"] " ")
                 (assoc all "skills" ["explain" "confirm" "confirm"])
                 (assoc all "skills" ["gate"]) (assoc all "completed" true)
                 (assoc all "reply" (apply str (repeat 301 "a"))) (dissoc all "example")]]
      (is (nil? (assess bad))))
    (let [next (update request "turns" conj (get-in request ["turns" 0]))]
      (is (some? (conversation/result next (assoc-in assessment ["feedback" "index"] 1))))))
  (doseq [[assess! status] [[nil 503] [(constantly {}) 503] [(constantly :rate-limited) 429]]]
    (is (= status (:status ((handler (atom []) assess!) (http request)))))))

(defn- response [part]
  {"status" "completed"
   "output" [{"type" "reasoning"}
             {"type" "message" "role" "assistant" "status" "completed" "content" [part]}]})

(deftest provider-boundary
  (let [logs (atom [])
        calls (atom [])
        text {"type" "output_text" "text" (json/write-value-as-string assessment)}
        result (atom (response text))
        service ((openai/factory {"OPENAI_API_KEY" "  " "open_ai_key" "fixture"}))
        call (handler logs (:assess! service))]
    (try
      (with-redefs [openai/send! (fn [_ key payload]
                                   (is (= "fixture" key))
                                   (swap! calls conj payload)
                                   (if (instance? Exception @result) (throw @result) @result))]
        (is (nil? (:assess! ((openai/factory {})))))
        (is (= 200 (:status (call (http request)))))
        (is (= 200 (:status (call (http (assoc request "variant" "challenge"))))))
        (let [[standard challenge] @calls]
          (is (= "gpt-5.4-mini" (:model standard)))
          (is (false? (:store standard)))
          (is (true? (get-in standard [:text :format :strict])))
          (is (= "json_schema" (get-in standard [:text :format :type])))
          (is (false? (get-in standard [:text :format :schema :additionalProperties])))
          (is (str/includes? (:instructions challenge) "sold out"))
          (is (not (str/includes? (:instructions standard) "sold out")))
          (is (= (get request "turns") (json/read-value (:input standard))))
          (is (not (re-find #"fixture|private-uid|Bearer" (pr-str @calls)))))
        (doseq [failure [(response {"type" "refusal"})
                         (assoc (response text) "status" "incomplete")
                         (response (assoc text "text" "{broken"))
                         (Exception. "private-error") nil]]
          (reset! result failure)
          (is (= 503 (:status (call (http request))))))
        (is (some #(= "provider_error" (:reason %)) @logs))
        (is (some #(= "invalid_output" (:reason %)) @logs))
        (is (not (re-find #"private-error|fixture|private-uid|Bearer|Heathrow" (pr-str @logs)))))
      (finally ((:close! service))))))

(deftest rate-and-concurrency-limits
  (let [time (atom 0)
        call (quota/limit identity #(deref time))]
    (dotimes [_ 12] (is (= :ok (call "a" :ok))))
    (is (= :rate-limited (call "a" :ok)))
    (dotimes [i 48] (call i :ok))
    (is (= :rate-limited (call "b" :ok)))
    (reset! time 60)
    (is (= :ok (call "a" :ok)))
    (dotimes [i 439] (swap! time + 60) (call i :ok))
    (is (= :rate-limited (call "b" :ok)))
    (reset! time 86400)
    (is (= :ok (call "b" :ok))))
  (let [call (quota/limit (fn [f] (f)) (constantly 0))
        ok (constantly :ok)]
    (is (= :rate-limited (call "a" (fn [] (call "a" ok)))))
    (let [nested (reduce (fn [f uid] (fn [] (call uid f))) ok (range 5))]
      (is (= :rate-limited (nested))))
    (is (thrown? Exception (call "a" (fn [] (throw (Exception.))))))
    (is (= :ok (call "a" ok)))))
