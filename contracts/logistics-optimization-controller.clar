;; Logistics Optimization Controller
;; Manages inventory, transportation, suppliers, and supply chain scenarios

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-insufficient-inventory (err u203))
(define-constant err-unauthorized (err u204))
(define-constant err-shipment-exists (err u205))

;; Data Variables
(define-data-var warehouse-count uint u0)
(define-data-var shipment-count uint u0)
(define-data-var supplier-count uint u0)
(define-data-var route-count uint u0)
(define-data-var optimization-enabled bool true)

;; Data Maps

;; Store warehouse information
(define-map warehouses
  { warehouse-id: uint }
  {
    location: (string-ascii 100),
    capacity: uint,
    current-inventory: uint,
    manager: principal,
    active: bool,
    created-at: uint
  }
)

;; Store inventory items
(define-map inventory
  { warehouse-id: uint, product-id: uint }
  {
    quantity: uint,
    reorder-point: uint,
    optimal-level: uint,
    last-updated: uint
  }
)

;; Store shipment information
(define-map shipments
  { shipment-id: uint }
  {
    from-warehouse: uint,
    to-warehouse: uint,
    product-id: uint,
    quantity: uint,
    status: (string-ascii 20),
    transport-mode: (string-ascii 20),
    estimated-delivery: uint,
    created-at: uint
  }
)

;; Store supplier information
(define-map suppliers
  { supplier-id: uint }
  {
    name: (string-ascii 100),
    reliability-score: uint,
    lead-time: uint,
    cost-rating: uint,
    active: bool,
    last-evaluated: uint
  }
)

;; Store transportation routes
(define-map routes
  { route-id: uint }
  {
    origin: (string-ascii 100),
    destination: (string-ascii 100),
    distance: uint,
    cost-per-unit: uint,
    avg-time: uint,
    active: bool
  }
)

;; Store supplier orders
(define-map supplier-orders
  { order-id: uint }
  {
    supplier-id: uint,
    product-id: uint,
    quantity: uint,
    warehouse-id: uint,
    status: (string-ascii 20),
    ordered-at: uint,
    expected-delivery: uint
  }
)

;; Store disruption events
(define-map disruptions
  { disruption-id: uint }
  {
    affected-route: uint,
    severity: uint,
    description: (string-ascii 200),
    active: bool,
    detected-at: uint
  }
)

;; Read-only functions

(define-read-only (get-warehouse (warehouse-id uint))
  (map-get? warehouses { warehouse-id: warehouse-id })
)

(define-read-only (get-inventory (warehouse-id uint) (product-id uint))
  (map-get? inventory { warehouse-id: warehouse-id, product-id: product-id })
)

(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

(define-read-only (get-supplier (supplier-id uint))
  (map-get? suppliers { supplier-id: supplier-id })
)

(define-read-only (get-route (route-id uint))
  (map-get? routes { route-id: route-id })
)

(define-read-only (get-warehouse-count)
  (ok (var-get warehouse-count))
)

(define-read-only (get-shipment-count)
  (ok (var-get shipment-count))
)

(define-read-only (get-supplier-count)
  (ok (var-get supplier-count))
)

(define-read-only (is-optimization-enabled)
  (ok (var-get optimization-enabled))
)

;; Calculate inventory health score
(define-read-only (calculate-inventory-health (warehouse-id uint) (product-id uint))
  (match (map-get? inventory { warehouse-id: warehouse-id, product-id: product-id })
    inv-data
      (let
        (
          (quantity (get quantity inv-data))
          (optimal (get optimal-level inv-data))
          (reorder (get reorder-point inv-data))
        )
        (if (<= quantity reorder)
            (ok u20)
            (if (>= quantity optimal)
                (ok u100)
                (ok (/ (* quantity u100) optimal))))
      )
    (err err-not-found)
  )
)

;; Public functions

;; Register a new warehouse
(define-public (register-warehouse (location (string-ascii 100)) (capacity uint) (manager principal))
  (let
    (
      (warehouse-id (+ (var-get warehouse-count) u1))
    )
    (asserts! (> capacity u0) err-invalid-input)
    
    (map-set warehouses
      { warehouse-id: warehouse-id }
      {
        location: location,
        capacity: capacity,
        current-inventory: u0,
        manager: manager,
        active: true,
        created-at: stacks-block-height
      }
    )
    (var-set warehouse-count warehouse-id)
    (ok warehouse-id)
  )
)

;; Update inventory level
(define-public (update-inventory (warehouse-id uint) (product-id uint) (quantity uint) (reorder-point uint) (optimal-level uint))
  (let
    (
      (warehouse (unwrap! (map-get? warehouses { warehouse-id: warehouse-id }) err-not-found))
    )
    (asserts! (get active warehouse) err-invalid-input)
    (asserts! (<= quantity (get capacity warehouse)) err-invalid-input)
    
    (map-set inventory
      { warehouse-id: warehouse-id, product-id: product-id }
      {
        quantity: quantity,
        reorder-point: reorder-point,
        optimal-level: optimal-level,
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Create a shipment
(define-public (create-shipment (from-warehouse uint) (to-warehouse uint) (product-id uint) (quantity uint) (transport-mode (string-ascii 20)) (estimated-delivery uint))
  (let
    (
      (from-wh (unwrap! (map-get? warehouses { warehouse-id: from-warehouse }) err-not-found))
      (to-wh (unwrap! (map-get? warehouses { warehouse-id: to-warehouse }) err-not-found))
      (inv-data (unwrap! (map-get? inventory { warehouse-id: from-warehouse, product-id: product-id }) err-not-found))
      (shipment-id (+ (var-get shipment-count) u1))
    )
    (asserts! (get active from-wh) err-invalid-input)
    (asserts! (get active to-wh) err-invalid-input)
    (asserts! (>= (get quantity inv-data) quantity) err-insufficient-inventory)
    
    (map-set shipments
      { shipment-id: shipment-id }
      {
        from-warehouse: from-warehouse,
        to-warehouse: to-warehouse,
        product-id: product-id,
        quantity: quantity,
        status: "in-transit",
        transport-mode: transport-mode,
        estimated-delivery: estimated-delivery,
        created-at: stacks-block-height
      }
    )
    
    ;; Update inventory
    (map-set inventory
      { warehouse-id: from-warehouse, product-id: product-id }
      (merge inv-data { quantity: (- (get quantity inv-data) quantity), last-updated: stacks-block-height })
    )
    
    (var-set shipment-count shipment-id)
    (ok shipment-id)
  )
)

;; Update shipment status
(define-public (update-shipment-status (shipment-id uint) (new-status (string-ascii 20)))
  (let
    (
      (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id }) err-not-found))
    )
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment { status: new-status })
    )
    (ok true)
  )
)

;; Register a supplier
(define-public (register-supplier (name (string-ascii 100)) (reliability-score uint) (lead-time uint) (cost-rating uint))
  (let
    (
      (supplier-id (+ (var-get supplier-count) u1))
    )
    (asserts! (<= reliability-score u100) err-invalid-input)
    (asserts! (> lead-time u0) err-invalid-input)
    (asserts! (<= cost-rating u100) err-invalid-input)
    
    (map-set suppliers
      { supplier-id: supplier-id }
      {
        name: name,
        reliability-score: reliability-score,
        lead-time: lead-time,
        cost-rating: cost-rating,
        active: true,
        last-evaluated: stacks-block-height
      }
    )
    (var-set supplier-count supplier-id)
    (ok supplier-id)
  )
)

;; Evaluate and update supplier
(define-public (evaluate-supplier (supplier-id uint) (new-reliability uint) (new-cost-rating uint))
  (let
    (
      (supplier (unwrap! (map-get? suppliers { supplier-id: supplier-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-reliability u100) err-invalid-input)
    (asserts! (<= new-cost-rating u100) err-invalid-input)
    
    (map-set suppliers
      { supplier-id: supplier-id }
      (merge supplier {
        reliability-score: new-reliability,
        cost-rating: new-cost-rating,
        last-evaluated: stacks-block-height
      })
    )
    (ok true)
  )
)

;; Add transportation route
(define-public (add-route (origin (string-ascii 100)) (destination (string-ascii 100)) (distance uint) (cost-per-unit uint) (avg-time uint))
  (let
    (
      (route-id (+ (var-get route-count) u1))
    )
    (asserts! (> distance u0) err-invalid-input)
    (asserts! (> cost-per-unit u0) err-invalid-input)
    (asserts! (> avg-time u0) err-invalid-input)
    
    (map-set routes
      { route-id: route-id }
      {
        origin: origin,
        destination: destination,
        distance: distance,
        cost-per-unit: cost-per-unit,
        avg-time: avg-time,
        active: true
      }
    )
    (var-set route-count route-id)
    (ok route-id)
  )
)

;; Report disruption
(define-public (report-disruption (disruption-id uint) (affected-route uint) (severity uint) (description (string-ascii 200)))
  (begin
    (asserts! (<= severity u100) err-invalid-input)
    (asserts! (is-some (map-get? routes { route-id: affected-route })) err-not-found)
    
    (map-set disruptions
      { disruption-id: disruption-id }
      {
        affected-route: affected-route,
        severity: severity,
        description: description,
        active: true,
        detected-at: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Resolve disruption
(define-public (resolve-disruption (disruption-id uint))
  (let
    (
      (disruption (unwrap! (map-get? disruptions { disruption-id: disruption-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set disruptions
      { disruption-id: disruption-id }
      (merge disruption { active: false })
    )
    (ok true)
  )
)

;; Toggle optimization
(define-public (toggle-optimization)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set optimization-enabled (not (var-get optimization-enabled)))
    (ok (var-get optimization-enabled))
  )
)

;; Deactivate warehouse
(define-public (deactivate-warehouse (warehouse-id uint))
  (let
    (
      (warehouse (unwrap! (map-get? warehouses { warehouse-id: warehouse-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set warehouses
      { warehouse-id: warehouse-id }
      (merge warehouse { active: false })
    )
    (ok true)
  )
)


;; title: logistics-optimization-controller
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

