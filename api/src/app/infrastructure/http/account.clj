(ns app.infrastructure.http.account
  (:require [app.infrastructure.database.accounts :as accounts]
            [app.infrastructure.http.authenticated :as authenticated]
            [app.infrastructure.http.contract :as contract]
            [clojure.string :as str]))

(defn valid-request? [body]
  (let [name (get body "displayName")]
    (and (map? body) (= #{"displayName"} (set (keys body)))
         (string? name) (<= (.codePointCount ^String name 0 (.length ^String name)) 100)
         (not (str/includes? name (str \u0000))))))

(defn handler [{:keys [data-source verify-uid]}]
  (authenticated/handler
   verify-uid
   (fn [request uid]
     (if-not data-source
       (contract/failure request 503)
       (let [name (get-in request [:payload "displayName"])
             row (case (:request-method request)
                   :get (accounts/find-by-uid data-source uid)
                   :post (accounts/create! data-source uid name)
                   :put (accounts/update! data-source uid name)
                   :delete (accounts/delete! data-source uid))]
         (if row
           {:status 200 :body {:firebaseUid (:firebase_uid row) :displayName (:display_name row)}}
           (contract/failure request 404)))))))
