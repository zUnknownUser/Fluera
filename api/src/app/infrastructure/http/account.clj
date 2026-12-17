(ns app.infrastructure.http.account
  (:require [app.infrastructure.database.accounts :as accounts]
            [app.infrastructure.http.contract :as contract]
            [clojure.string :as str]
            [jsonista.core :as json])
  (:import [java.io InputStream]))

(def allowed-methods #{:get :post :put :delete})

(defn prepare [request limit no-body-error]
  (let [method (:request-method request)
        raw (get-in request [:headers "content-length"])
        size (when raw (parse-long raw))]
    (cond
      (not (allowed-methods method)) {:error 405}
      (not (or (nil? (:query-string request)) (= "" (:query-string request)))) {:error 400}
      (and raw (or (nil? size) (neg? size))) {:error 400}
      (and size (> size limit)) {:error 413}
      (#{:get :delete} method)
      (if-let [error (no-body-error request limit)] {:error error} {:request request})
      :else
      (let [content-type (get-in request [:headers "content-type"] "")]
        (if-not (re-matches #"(?i)application/json(?:\s*;\s*charset=utf-8)?" content-type)
          {:error 400}
          (try
            (let [stream (:body request)
                  bytes (if stream (.readNBytes ^InputStream stream (inc (int limit))) (byte-array 0))]
              (if (> (alength bytes) limit)
                {:error 413}
                (let [body (json/read-value bytes)
                      name (get body "displayName")]
                  (if (and (map? body) (= #{"displayName"} (set (keys body)))
                           (string? name) (<= (.codePointCount ^String name 0 (.length ^String name)) 100)
                           (not (str/includes? name (str \u0000))))
                    {:request (assoc request :account-name name)}
                    {:error 400}))))
            (catch Exception _ {:error 400})))))))

(defn- bearer [request]
  (let [header (get-in request [:headers "authorization"] "")]
    (when (<= (count header) 8192)
      (second (re-matches #"(?i)Bearer ([A-Za-z0-9._-]+)" header)))))

(defn handler [{:keys [data-source verify-uid]}]
  (fn [request]
    (if-let [token (bearer request)]
      (let [identity (try
                       (if verify-uid {:uid (verify-uid token)} {:error 503})
                       (catch clojure.lang.ExceptionInfo e
                         {:error (if (= :unauthenticated (:reason (ex-data e))) 401 503)})
                       (catch Exception _ {:error 503}))]
        (if-let [error (:error identity)]
          (contract/failure request error)
          (let [uid (:uid identity)]
            (if-not (and data-source (string? uid) (<= 1 (count uid) 128))
              (contract/failure request 503)
              (let [row (case (:request-method request)
                          :get (accounts/find-by-uid data-source uid)
                          :post (accounts/create! data-source uid (:account-name request))
                          :put (accounts/update! data-source uid (:account-name request))
                          :delete (accounts/delete! data-source uid))]
                (if row
                  {:status 200 :body {:firebaseUid (:firebase_uid row) :displayName (:display_name row)}}
                  (contract/failure request 404)))))))
      (contract/failure request 401))))
