(ns app.infrastructure.http.authenticated
  (:require [app.infrastructure.http.contract :as contract]
            [jsonista.core :as json])
  (:import [com.fasterxml.jackson.core JsonParser$Feature]
           [com.fasterxml.jackson.databind DeserializationFeature]
           [java.io InputStream]))

(def ^:private mapper
  (doto (json/object-mapper)
    (.configure JsonParser$Feature/STRICT_DUPLICATE_DETECTION true)
    (.configure DeserializationFeature/FAIL_ON_TRAILING_TOKENS true)))

(defn- prepare-json [request limit valid?]
  (if-not (re-matches #"(?i)application/json(?:\s*;\s*charset=utf-8)?"
                      (get-in request [:headers "content-type"] ""))
    {:error 400}
    (try
      (let [stream (:body request)
            bytes (if stream (.readNBytes ^InputStream stream (inc (int limit))) (byte-array 0))]
        (if (> (alength bytes) limit)
          {:error 413}
          (let [body (json/read-value bytes mapper)]
            (if (valid? body)
              {:request (assoc request :payload body)}
              {:error 400}))))
      (catch Exception _ {:error 400}))))

(defn prepare [request limit no-body-error {:keys [methods valid?]}]
  (let [method (:request-method request)
        raw (get-in request [:headers "content-length"])
        size (when raw (parse-long raw))]
    (cond
      (not (methods method)) {:error 405}
      (not (or (nil? (:query-string request)) (= "" (:query-string request)))) {:error 400}
      (and raw (or (nil? size) (neg? size))) {:error 400}
      (and size (> size limit)) {:error 413}
      (#{:get :delete} method)
      (if-let [error (no-body-error request limit)] {:error error} {:request request})
      :else (prepare-json request limit valid?))))

(defn- bearer [request]
  (let [header (get-in request [:headers "authorization"] "")]
    (when (<= (count header) 8192)
      (second (re-matches #"(?i)Bearer ([A-Za-z0-9._-]+)" header)))))

(defn- verify [verify-uid token]
  (try
    (let [uid (when verify-uid (verify-uid token))]
      (if (and (string? uid) (<= 1 (count uid) 128)) {:uid uid} {:error 503}))
    (catch clojure.lang.ExceptionInfo e
      {:error (if (= :unauthenticated (:reason (ex-data e))) 401 503)})
    (catch Exception _ {:error 503})))

(defn handler [verify-uid action]
  (fn [request]
    (if-let [token (bearer request)]
      (let [{:keys [uid error]} (verify verify-uid token)]
        (if error (contract/failure request error) (action request uid)))
      (contract/failure request 401))))
