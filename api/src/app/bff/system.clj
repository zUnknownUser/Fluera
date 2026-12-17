(ns app.bff.system)

;; A superfície pública é deliberadamente menor que o estado do processo.
(defn health [] {:status "ok"})

(defn readiness [available?]
  (when available? {:status "ready"}))

(defn info [] {:apiVersion "v1"})
