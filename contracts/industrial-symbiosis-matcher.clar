;; Industrial Symbiosis Matcher Contract
;; Matches businesses with complementary waste streams and resource needs

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-material (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-status (err u105))
(define-constant err-match-not-pending (err u106))

;; Data Variables
(define-data-var material-id-nonce uint u0)
(define-data-var match-id-nonce uint u0)
(define-data-var business-count uint u0)

;; Data Maps
(define-map businesses
  principal
  {
    name: (string-ascii 100),
    industry: (string-ascii 50),
    location: (string-ascii 100),
    registered-at: uint,
    active: bool
  }
)

(define-map materials
  uint
  {
    business: principal,
    material-type: (string-ascii 50),
    category: (string-ascii 30),
    quantity: uint,
    unit: (string-ascii 20),
    quality-grade: (string-ascii 20),
    available: bool,
    listed-at: uint,
    regulatory-status: (string-ascii 50)
  }
)

(define-map material-requirements
  uint
  {
    business: principal,
    material-type: (string-ascii 50),
    category: (string-ascii 30),
    quantity-needed: uint,
    unit: (string-ascii 20),
    min-quality-grade: (string-ascii 20),
    created-at: uint,
    active: bool
  }
)

(define-map matches
  uint
  {
    supplier: principal,
    requester: principal,
    material-id: uint,
    requirement-id: uint,
    quantity: uint,
    status: (string-ascii 20),
    created-at: uint,
    logistics-coordinated: bool,
    compliance-verified: bool
  }
)

(define-map business-materials
  principal
  (list 50 uint)
)

(define-map business-requirements
  principal
  (list 50 uint)
)

;; Private Functions
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

;; Public Functions

;; Register a business
(define-public (register-business (name (string-ascii 100)) (industry (string-ascii 50)) (location (string-ascii 100)))
  (let
    ((business-exists (map-get? businesses tx-sender)))
    (asserts! (is-none business-exists) err-already-exists)
    (map-set businesses tx-sender {
      name: name,
      industry: industry,
      location: location,
      registered-at: stacks-block-height,
      active: true
    })
    (var-set business-count (+ (var-get business-count) u1))
    (ok true)
  )
)

;; List available material
(define-public (list-material 
  (material-type (string-ascii 50))
  (category (string-ascii 30))
  (quantity uint)
  (unit (string-ascii 20))
  (quality-grade (string-ascii 20))
  (regulatory-status (string-ascii 50)))
  (let
    ((material-id (+ (var-get material-id-nonce) u1))
     (business (unwrap! (map-get? businesses tx-sender) err-not-found)))
    (asserts! (get active business) err-unauthorized)
    (map-set materials material-id {
      business: tx-sender,
      material-type: material-type,
      category: category,
      quantity: quantity,
      unit: unit,
      quality-grade: quality-grade,
      available: true,
      listed-at: stacks-block-height,
      regulatory-status: regulatory-status
    })
    (var-set material-id-nonce material-id)
    (map-set business-materials tx-sender 
      (unwrap! (as-max-len? (append (default-to (list) (map-get? business-materials tx-sender)) material-id) u50) err-invalid-material))
    (ok material-id)
  )
)

;; Create material requirement
(define-public (create-requirement
  (material-type (string-ascii 50))
  (category (string-ascii 30))
  (quantity-needed uint)
  (unit (string-ascii 20))
  (min-quality-grade (string-ascii 20)))
  (let
    ((requirement-id (+ (var-get material-id-nonce) u1))
     (business (unwrap! (map-get? businesses tx-sender) err-not-found)))
    (asserts! (get active business) err-unauthorized)
    (map-set material-requirements requirement-id {
      business: tx-sender,
      material-type: material-type,
      category: category,
      quantity-needed: quantity-needed,
      unit: unit,
      min-quality-grade: min-quality-grade,
      created-at: stacks-block-height,
      active: true
    })
    (var-set material-id-nonce requirement-id)
    (map-set business-requirements tx-sender
      (unwrap! (as-max-len? (append (default-to (list) (map-get? business-requirements tx-sender)) requirement-id) u50) err-invalid-material))
    (ok requirement-id)
  )
)

;; Create match between supplier and requester
(define-public (create-match (material-id uint) (requirement-id uint) (quantity uint))
  (let
    ((material (unwrap! (map-get? materials material-id) err-not-found))
     (requirement (unwrap! (map-get? material-requirements requirement-id) err-not-found))
     (match-id (+ (var-get match-id-nonce) u1)))
    (asserts! (get available material) err-invalid-status)
    (asserts! (get active requirement) err-invalid-status)
    (asserts! (is-eq (get material-type material) (get material-type requirement)) err-invalid-material)
    (asserts! (<= quantity (get quantity material)) err-invalid-material)
    (map-set matches match-id {
      supplier: (get business material),
      requester: (get business requirement),
      material-id: material-id,
      requirement-id: requirement-id,
      quantity: quantity,
      status: "pending",
      created-at: stacks-block-height,
      logistics-coordinated: false,
      compliance-verified: false
    })
    (var-set match-id-nonce match-id)
    (ok match-id)
  )
)

;; Confirm logistics coordination
(define-public (confirm-logistics (match-id uint))
  (let
    ((match-data (unwrap! (map-get? matches match-id) err-not-found)))
    (asserts! (or (is-eq tx-sender (get supplier match-data)) (is-eq tx-sender (get requester match-data))) err-unauthorized)
    (map-set matches match-id (merge match-data { logistics-coordinated: true }))
    (ok true)
  )
)

;; Verify compliance
(define-public (verify-compliance (match-id uint))
  (let
    ((match-data (unwrap! (map-get? matches match-id) err-not-found)))
    (asserts! (is-contract-owner) err-owner-only)
    (map-set matches match-id (merge match-data { compliance-verified: true }))
    (ok true)
  )
)

;; Approve match
(define-public (approve-match (match-id uint))
  (let
    ((match-data (unwrap! (map-get? matches match-id) err-not-found)))
    (asserts! (or (is-eq tx-sender (get supplier match-data)) (is-eq tx-sender (get requester match-data))) err-unauthorized)
    (asserts! (is-eq (get status match-data) "pending") err-match-not-pending)
    (map-set matches match-id (merge match-data { status: "approved" }))
    (ok true)
  )
)

;; Complete match
(define-public (complete-match (match-id uint))
  (let
    ((match-data (unwrap! (map-get? matches match-id) err-not-found)))
    (asserts! (is-eq tx-sender (get requester match-data)) err-unauthorized)
    (asserts! (is-eq (get status match-data) "approved") err-invalid-status)
    (asserts! (get logistics-coordinated match-data) err-invalid-status)
    (asserts! (get compliance-verified match-data) err-invalid-status)
    (map-set matches match-id (merge match-data { status: "completed" }))
    (ok true)
  )
)

;; Update material availability
(define-public (update-material-availability (material-id uint) (available bool))
  (let
    ((material (unwrap! (map-get? materials material-id) err-not-found)))
    (asserts! (is-eq tx-sender (get business material)) err-unauthorized)
    (map-set materials material-id (merge material { available: available }))
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-business (business principal))
  (ok (map-get? businesses business))
)

(define-read-only (get-material (material-id uint))
  (ok (map-get? materials material-id))
)

(define-read-only (get-requirement (requirement-id uint))
  (ok (map-get? material-requirements requirement-id))
)

(define-read-only (get-match (match-id uint))
  (ok (map-get? matches match-id))
)

(define-read-only (get-business-materials (business principal))
  (ok (map-get? business-materials business))
)

(define-read-only (get-business-requirements (business principal))
  (ok (map-get? business-requirements business))
)

(define-read-only (get-total-businesses)
  (ok (var-get business-count))
)

(define-read-only (get-material-count)
  (ok (var-get material-id-nonce))
)

(define-read-only (get-match-count)
  (ok (var-get match-id-nonce))
)

;; title: industrial-symbiosis-matcher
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

