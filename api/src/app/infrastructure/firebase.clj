(ns app.infrastructure.firebase
  (:require [clojure.string :as str])
  (:import [com.google.auth.oauth2 GoogleCredentials ServiceAccountCredentials]
           [com.google.firebase FirebaseApp FirebaseOptions]
           [com.google.firebase.auth FirebaseAuth FirebaseAuthException]
           [java.util UUID]
           [java.io ByteArrayInputStream]
           [java.nio.charset StandardCharsets]))

(defn- credentials [project-id service-json default-provider]
  (if (nil? service-json)
    (default-provider)
    (do
      (when (or (str/blank? service-json) (> (count service-json) 65536))
        (throw (ex-info "Invalid Firebase credential configuration" {:reason :auth-configuration})))
      (let [credential (try
                         (with-open [input (ByteArrayInputStream. (.getBytes ^String service-json StandardCharsets/UTF_8))]
                           (ServiceAccountCredentials/fromStream input))
                         (catch Exception _
                           (throw (ex-info "Invalid Firebase credential configuration" {:reason :auth-configuration}))))]
        (when-not (= project-id (.getProjectId credential))
          (throw (ex-info "Firebase credential project mismatch" {:reason :auth-configuration})))
        credential))))

(defn create-auth [project-id]
  (when (str/blank? project-id)
    (throw (ex-info "FIREBASE_PROJECT_ID is required" {:reason :auth-configuration})))
  (let [options (-> (FirebaseOptions/builder)
                    (.setProjectId project-id)
                    (.setCredentials (credentials project-id (System/getenv "FIREBASE_SERVICE_ACCOUNT_JSON") #(GoogleCredentials/getApplicationDefault)))
                    (.build))
        app (FirebaseApp/initializeApp options (str "fluera-" (UUID/randomUUID)))]
    {:app app :auth (FirebaseAuth/getInstance app)}))

(defn verify-uid [^FirebaseAuth auth token]
  (try
    (.getUid (.verifyIdToken auth token true))
    (catch FirebaseAuthException e
      (if (contains? #{"EXPIRED_ID_TOKEN" "INVALID_ID_TOKEN" "REVOKED_ID_TOKEN" "USER_DISABLED" "USER_NOT_FOUND" "INVALID_ARGUMENT"} (some-> e .getAuthErrorCode .name))
        (throw (ex-info "unauthenticated" {:reason :unauthenticated}))
        (throw e)))))

(defn close! [{:keys [^FirebaseApp app]}]
  (.delete app))

(defn service [project-id]
  (let [instance (delay (create-auth project-id))]
    {:verify-uid (fn [token] (verify-uid (:auth @instance) token))
     :close! (fn [] (when (realized? instance) (close! @instance)))}))
