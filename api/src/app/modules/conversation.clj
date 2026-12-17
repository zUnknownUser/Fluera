(ns app.modules.conversation
  (:require [clojure.string :as str]
            [malli.core :as m]))

(defn- speech [limit]
  ;; O contrato conta pontos de código, não unidades UTF-16.
  [:fn {:json-schema {:type "string" :minLength 1 :maxLength limit}}
   (fn [s]
     (and (string? s)
          (<= (.codePointCount ^String s 0 (.length ^String s)) limit)
          (not (str/includes? s (str \u0000)))
          (re-find #"(?U)\S" s)))])

(def valid-request?
  (m/validator
   [:map {:closed true}
    ["scenario" [:= "missed-flight"]]
    ["variant" [:enum "standard" "challenge"]]
    ["turns" [:vector {:min 1 :max 10}
              [:map {:closed true}
               ["maya" (speech 300)]
               ["learner" (speech 500)]
               ["help" [:int {:min 0 :max 3}]]]]]]))

(def valid-voice-request?
  (m/validator [:map {:closed true} ["text" (speech 300)]]))

(def assessment-schema
  [:map {:closed true}
   ["reply" (speech 300)]
   ["skills" [:vector {:max 3} [:enum "explain" "deadline" "confirm"]]]
   ["hint" (speech 300)]
   ["starter" (speech 300)]
   ["example" (speech 300)]
   ["feedback" [:map {:closed true}
                ["index" [:int {:min 0 :max 9}]]
                ["strength" (speech 300)]
                ["improvement" (speech 300)]
                ["alternative" (speech 300)]]]])

(def ^:private valid-assessment? (m/validator assessment-schema))

(defn result [request assessment]
  (when (valid-assessment? assessment)
    (let [skills (get assessment "skills")
          index (get-in assessment ["feedback" "index"])]
      (when (and (= (count skills) (count (set skills)))
                 (< index (count (get request "turns"))))
        ;; Conclusão depende só das três habilidades. Perguntar o portão é opcional.
        (assoc assessment "completed" (= 3 (count skills)))))))

(def valid-response?
  (m/validator (conj assessment-schema ["completed" :boolean])))
