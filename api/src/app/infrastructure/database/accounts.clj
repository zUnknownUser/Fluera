(ns app.infrastructure.database.accounts
  (:require [next.jdbc :as jdbc]
            [next.jdbc.result-set :as rs]))

(def ^:private options {:builder-fn rs/as-unqualified-lower-maps})

(defn find-by-uid [ds uid]
  (jdbc/execute-one! ds ["SELECT firebase_uid, display_name FROM accounts WHERE firebase_uid = ?" uid] options))

(defn create! [ds uid display-name]
  (jdbc/execute-one! ds ["INSERT INTO accounts (firebase_uid, display_name) VALUES (?, ?) ON CONFLICT (firebase_uid) DO NOTHING" uid display-name])
  (find-by-uid ds uid))

(defn update! [ds uid display-name]
  (jdbc/execute-one! ds ["UPDATE accounts SET display_name = ?, updated_at = now() WHERE firebase_uid = ? RETURNING firebase_uid, display_name" display-name uid] options))

(defn delete! [ds uid]
  (jdbc/execute-one! ds ["DELETE FROM accounts WHERE firebase_uid = ? RETURNING firebase_uid, display_name" uid] options))
