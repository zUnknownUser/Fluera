(ns app.infrastructure.firebase-test
  (:require [app.infrastructure.firebase :as firebase]
            [clojure.string :as str]
            [jsonista.core :as json]
            [clojure.test :refer [deftest is]]))

(deftest credential-source-is-fail-closed
  (let [calls (atom 0)
        fallback (fn [] (swap! calls inc) :adc)]
    (is (= :adc (#'firebase/credentials "project" nil fallback)))
    (doseq [raw ["" "not-a-real-secret" (apply str (repeat 65537 "x"))]]
      (let [error (try (#'firebase/credentials "project" raw fallback)
                       (catch clojure.lang.ExceptionInfo e e))]
        (is (= :auth-configuration (:reason (ex-data error))))
        (when (seq raw) (is (not (str/includes? (str error) raw))))))
    (is (= 1 @calls))))

(deftest project-id-is-required
  (is (thrown? clojure.lang.ExceptionInfo (firebase/create-auth nil))))

(deftest service-account-input-and-project-check
  ;; Key pair exists only in this process; it has no cloud identity or permissions.
  (let [generator (java.security.KeyPairGenerator/getInstance "RSA")
        _ (.initialize generator 2048)
        pair (.generateKeyPair generator)
        encoded (.encodeToString (java.util.Base64/getMimeEncoder 64 (.getBytes "\n" "US-ASCII"))
                                 (.getEncoded (.getPrivate pair)))
        pem (str "-----BEGIN PRIVATE KEY-----\n" encoded "\n-----END PRIVATE KEY-----\n")
        input (json/write-value-as-string {"type" "service_account"
                                           "project_id" "test-project"
                                           "private_key_id" "fake"
                                           "private_key" pem
                                           "client_email" "test@test-project.iam.gserviceaccount.com"
                                           "client_id" "123"
                                           "token_uri" "https://oauth2.googleapis.com/token"})
        credential (#'firebase/credentials "test-project" input #(throw (Exception. "unexpected ADC")))
        mismatch (try (#'firebase/credentials "other-project" input #(throw (Exception. "unexpected ADC")))
                      (catch clojure.lang.ExceptionInfo e e))]
    (is (= "test-project" (.getProjectId credential)))
    (is (= :auth-configuration (:reason (ex-data mismatch))))
    (is (not (str/includes? (str mismatch) pem)))))
