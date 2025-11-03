;; Demand Forecasting Engine
;; Predicts product demand using historical data, seasonality, and market trends

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var forecast-count uint u0)
(define-data-var product-count uint u0)
(define-data-var trend-analysis-enabled bool true)

;; Data Maps

;; Store product information
(define-map products
  { product-id: uint }
  {
    name: (string-ascii 100),
    category: (string-ascii 50),
    base-demand: uint,
    seasonality-factor: uint,
    active: bool,
    created-at: uint
  }
)

;; Store historical demand data
(define-map demand-history
  { product-id: uint, period: uint }
  {
    actual-demand: uint,
    recorded-at: uint,
    external-factors: (string-ascii 200)
  }
)

;; Store forecast data
(define-map forecasts
  { forecast-id: uint }
  {
    product-id: uint,
    predicted-demand: uint,
    confidence-level: uint,
    forecast-horizon: uint,
    created-by: principal,
    created-at: uint,
    status: (string-ascii 20)
  }
)

;; Store seasonal patterns
(define-map seasonal-patterns
  { product-id: uint, season: (string-ascii 20) }
  {
    multiplier: uint,
    confidence: uint,
    last-updated: uint
  }
)

;; Store trending products
(define-map trending-products
  { product-id: uint }
  {
    trend-score: uint,
    growth-rate: uint,
    ranking: uint,
    calculated-at: uint
  }
)

;; Store external factors
(define-map external-factors
  { factor-id: uint }
  {
    factor-type: (string-ascii 50),
    impact-score: uint,
    description: (string-ascii 200),
    active: bool
  }
)

;; Read-only functions

(define-read-only (get-product (product-id uint))
  (map-get? products { product-id: product-id })
)

(define-read-only (get-forecast (forecast-id uint))
  (map-get? forecasts { forecast-id: forecast-id })
)

(define-read-only (get-demand-history (product-id uint) (period uint))
  (map-get? demand-history { product-id: product-id, period: period })
)

(define-read-only (get-seasonal-pattern (product-id uint) (season (string-ascii 20)))
  (map-get? seasonal-patterns { product-id: product-id, season: season })
)

(define-read-only (get-trending-product (product-id uint))
  (map-get? trending-products { product-id: product-id })
)

(define-read-only (get-forecast-count)
  (ok (var-get forecast-count))
)

(define-read-only (get-product-count)
  (ok (var-get product-count))
)

(define-read-only (is-trend-analysis-enabled)
  (ok (var-get trend-analysis-enabled))
)

;; Public functions

;; Register a new product for forecasting
(define-public (register-product (name (string-ascii 100)) (category (string-ascii 50)) (base-demand uint) (seasonality-factor uint))
  (let
    (
      (product-id (+ (var-get product-count) u1))
    )
    (asserts! (> base-demand u0) err-invalid-input)
    (asserts! (<= seasonality-factor u200) err-invalid-input)
    (asserts! (is-none (map-get? products { product-id: product-id })) err-already-exists)
    
    (map-set products
      { product-id: product-id }
      {
        name: name,
        category: category,
        base-demand: base-demand,
        seasonality-factor: seasonality-factor,
        active: true,
        created-at: stacks-block-height
      }
    )
    (var-set product-count product-id)
    (ok product-id)
  )
)

;; Record historical demand data
(define-public (record-demand (product-id uint) (period uint) (actual-demand uint) (factor-description (string-ascii 200)))
  (let
    (
      (product (unwrap! (map-get? products { product-id: product-id }) err-not-found))
    )
    (asserts! (get active product) err-invalid-input)
    
    (map-set demand-history
      { product-id: product-id, period: period }
      {
        actual-demand: actual-demand,
        recorded-at: stacks-block-height,
        external-factors: factor-description
      }
    )
    (ok true)
  )
)

;; Create a demand forecast
(define-public (create-forecast (product-id uint) (forecast-horizon uint))
  (let
    (
      (product (unwrap! (map-get? products { product-id: product-id }) err-not-found))
      (forecast-id (+ (var-get forecast-count) u1))
      (base-demand (get base-demand product))
      (seasonality (get seasonality-factor product))
      (predicted-demand (/ (* base-demand seasonality) u100))
      (confidence (calculate-confidence product-id forecast-horizon))
    )
    (asserts! (get active product) err-invalid-input)
    (asserts! (> forecast-horizon u0) err-invalid-input)
    (asserts! (<= forecast-horizon u365) err-invalid-input)
    
    (map-set forecasts
      { forecast-id: forecast-id }
      {
        product-id: product-id,
        predicted-demand: predicted-demand,
        confidence-level: confidence,
        forecast-horizon: forecast-horizon,
        created-by: tx-sender,
        created-at: stacks-block-height,
        status: "active"
      }
    )
    (var-set forecast-count forecast-id)
    (ok forecast-id)
  )
)

;; Update seasonal pattern
(define-public (update-seasonal-pattern (product-id uint) (season (string-ascii 20)) (multiplier uint) (confidence uint))
  (let
    (
      (product (unwrap! (map-get? products { product-id: product-id }) err-not-found))
    )
    (asserts! (get active product) err-invalid-input)
    (asserts! (> multiplier u0) err-invalid-input)
    (asserts! (<= multiplier u500) err-invalid-input)
    (asserts! (<= confidence u100) err-invalid-input)
    
    (map-set seasonal-patterns
      { product-id: product-id, season: season }
      {
        multiplier: multiplier,
        confidence: confidence,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Update trending product status
(define-public (update-trending-status (product-id uint) (trend-score uint) (growth-rate uint) (ranking uint))
  (let
    (
      (product (unwrap! (map-get? products { product-id: product-id }) err-not-found))
    )
    (asserts! (get active product) err-invalid-input)
    (asserts! (var-get trend-analysis-enabled) err-unauthorized)
    (asserts! (<= trend-score u1000) err-invalid-input)
    (asserts! (<= growth-rate u500) err-invalid-input)
    
    (map-set trending-products
      { product-id: product-id }
      {
        trend-score: trend-score,
        growth-rate: growth-rate,
        ranking: ranking,
        calculated-at: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Add external factor
(define-public (add-external-factor (factor-id uint) (factor-type (string-ascii 50)) (impact-score uint) (description (string-ascii 200)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= impact-score u100) err-invalid-input)
    
    (map-set external-factors
      { factor-id: factor-id }
      {
        factor-type: factor-type,
        impact-score: impact-score,
        description: description,
        active: true
      }
    )
    (ok true)
  )
)

;; Deactivate product
(define-public (deactivate-product (product-id uint))
  (let
    (
      (product (unwrap! (map-get? products { product-id: product-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set products
      { product-id: product-id }
      (merge product { active: false })
    )
    (ok true)
  )
)

;; Toggle trend analysis
(define-public (toggle-trend-analysis)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set trend-analysis-enabled (not (var-get trend-analysis-enabled)))
    (ok (var-get trend-analysis-enabled))
  )
)

;; Private functions

;; Calculate forecast confidence level
(define-private (calculate-confidence (product-id uint) (horizon uint))
  (let
    (
      (base-confidence u85)
      (horizon-penalty (/ horizon u10))
      (final-confidence (if (> base-confidence horizon-penalty)
                           (- base-confidence horizon-penalty)
                           u50))
    )
    (if (<= final-confidence u100)
        final-confidence
        u100)
  )
)


;; title: demand-forecasting-engine
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

