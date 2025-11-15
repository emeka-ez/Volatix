;; Options Trading Contract
;; A decentralized options trading platform for STX

;; Error constants
(define-constant error-option-not-found (err u1800))
(define-constant error-option-expired (err u1801))
(define-constant error-insufficient-collateral (err u1802))
(define-constant error-not-authorized (err u1803))
(define-constant error-invalid-strike (err u1804))
(define-constant error-already-exercised (err u1805))
(define-constant error-out-of-money (err u1806))
(define-constant error-invalid-premium (err u1807))

;; Constants
(define-constant option-call u0)
(define-constant option-put u1)
(define-constant option-active u0)
(define-constant option-exercised u1)
(define-constant option-expired u2)

;; Data variables
(define-data-var next-option-id uint u0)
(define-data-var price-oracle principal tx-sender)

;; Data maps
(define-map options-registry
  { option-id: uint }
  {
    writer: principal,
    holder: (optional principal),
    option-type: uint,
    strike-price: uint,
    premium: uint,
    expiry-block: uint,
    collateral-amount: uint,
    status: uint,
    created-at: uint,
    underlying-asset: (string-ascii 10)
  }
)

(define-map option-collateral-registry
  { option-id: uint }
  { locked-amount: uint, released: bool }
)

(define-map user-position-registry
  { user: principal, option-id: uint }
  { position-type: (string-ascii 10), entry-price: uint }
)

(define-map market-price-registry
  { asset: (string-ascii 10) }
  { price: uint, last-updated: uint }
)

(define-map exercise-history-registry
  { option-id: uint }
  {
    exercised-at: uint,
    exercise-price: uint,
    profit: uint
  }
)

;; Write/Create an option
(define-public (write-option
  (option-type uint)
  (strike-price uint)
  (premium uint)
  (expiry-duration uint)
  (underlying-asset (string-ascii 10))
)
  (let
    (
      (option-id (+ (var-get next-option-id) u1))
      (expiry-block (+ block-height expiry-duration))
      (collateral-needed (if (is-eq option-type option-call) 
        strike-price
        strike-price
      ))
    )
    (asserts! (or (is-eq option-type option-call) (is-eq option-type option-put)) error-invalid-strike)
    (asserts! (> strike-price u0) error-invalid-strike)
    (asserts! (> premium u0) error-invalid-premium)
    (asserts! (> expiry-duration u144) error-option-expired)
    (asserts! (>= (stx-get-balance tx-sender) collateral-needed) error-insufficient-collateral)
    
    (try! (stx-transfer? collateral-needed tx-sender (as-contract tx-sender)))
    
    (map-set options-registry
      { option-id: option-id }
      {
        writer: tx-sender,
        holder: none,
        option-type: option-type,
        strike-price: strike-price,
        premium: premium,
        expiry-block: expiry-block,
        collateral-amount: collateral-needed,
        status: option-active,
        created-at: block-height,
        underlying-asset: underlying-asset
      }
    )
    
    (map-set option-collateral-registry
      { option-id: option-id }
      { locked-amount: collateral-needed, released: false }
    )
    
    (map-set user-position-registry
      { user: tx-sender, option-id: option-id }
      { position-type: "short", entry-price: premium }
    )
    
    (var-set next-option-id option-id)
    (ok option-id)
  )
)

;; Buy an option
(define-public (buy-option (option-id uint))
  (let
    (
      (option-data (unwrap! (map-get? options-registry { option-id: option-id }) error-option-not-found))
      (premium (get premium option-data))
    )
    (asserts! (is-eq (get status option-data) option-active) error-already-exercised)
    (asserts! (<= block-height (get expiry-block option-data)) error-option-expired)
    (asserts! (is-none (get holder option-data)) error-already-exercised)
    (asserts! (not (is-eq tx-sender (get writer option-data))) error-not-authorized)
    (asserts! (>= (stx-get-balance tx-sender) premium) error-insufficient-collateral)
    
    (try! (stx-transfer? premium tx-sender (get writer option-data)))
    
    (map-set options-registry
      { option-id: option-id }
      (merge option-data { holder: (some tx-sender) })
    )
    
    (map-set user-position-registry
      { user: tx-sender, option-id: option-id }
      { position-type: "long", entry-price: premium }
    )
    
    (ok true)
  )
)

;; Exercise an option
(define-public (exercise-option (option-id uint) (current-price uint))
  (let
    (
      (option-data (unwrap! (map-get? options-registry { option-id: option-id }) error-option-not-found))
      (collateral-data (unwrap! (map-get? option-collateral-registry { option-id: option-id }) error-option-not-found))
      (holder (unwrap! (get holder option-data) error-not-authorized))
      (strike (get strike-price option-data))
      (option-type-val (get option-type option-data))
      (is-profitable (if (is-eq option-type-val option-call)
        (> current-price strike)
        (< current-price strike)
      ))
      (profit (if is-profitable
        (if (is-eq option-type-val option-call)
          (- current-price strike)
          (- strike current-price)
        )
        u0
      ))
    )
    (asserts! (is-eq tx-sender holder) error-not-authorized)
    (asserts! (is-eq (get status option-data) option-active) error-already-exercised)
    (asserts! (<= block-height (get expiry-block option-data)) error-option-expired)
    (asserts! (is-eq tx-sender (var-get price-oracle)) error-not-authorized)
    (asserts! is-profitable error-out-of-money)
    
    (if (> profit u0)
      (try! (as-contract (stx-transfer? profit tx-sender holder)))
      true
    )
    
    (let ((remaining-collateral (- (get locked-amount collateral-data) profit)))
      (if (> remaining-collateral u0)
        (try! (as-contract (stx-transfer? remaining-collateral tx-sender (get writer option-data))))
        true
      )
    )
    
    (map-set options-registry
      { option-id: option-id }
      (merge option-data { status: option-exercised })
    )
    
    (map-set option-collateral-registry
      { option-id: option-id }
      (merge collateral-data { released: true })
    )
    
    (map-set exercise-history-registry
      { option-id: option-id }
      {
        exercised-at: block-height,
        exercise-price: current-price,
        profit: profit
      }
    )
    
    (ok profit)
  )
)

;; Expire worthless option and release collateral
(define-public (expire-option (option-id uint))
  (let
    (
      (option-data (unwrap! (map-get? options-registry { option-id: option-id }) error-option-not-found))
      (collateral-data (unwrap! (map-get? option-collateral-registry { option-id: option-id }) error-option-not-found))
    )
    (asserts! (is-eq (get status option-data) option-active) error-already-exercised)
    (asserts! (> block-height (get expiry-block option-data)) error-option-expired)
    
    (try! (as-contract (stx-transfer? (get locked-amount collateral-data) tx-sender (get writer option-data))))
    
    (map-set options-registry
      { option-id: option-id }
      (merge option-data { status: option-expired })
    )
    
    (map-set option-collateral-registry
      { option-id: option-id }
      (merge collateral-data { released: true })
    )
    
    (ok true)
  )
)

;; Close position early (for option holders)
(define-public (close-position (option-id uint) (sale-price uint) (buyer principal))
  (let
    (
      (option-data (unwrap! (map-get? options-registry { option-id: option-id }) error-option-not-found))
      (holder (unwrap! (get holder option-data) error-not-authorized))
    )
    (asserts! (is-eq tx-sender holder) error-not-authorized)
    (asserts! (is-eq (get status option-data) option-active) error-already-exercised)
    (asserts! (<= block-height (get expiry-block option-data)) error-option-expired)
    (asserts! (> sale-price u0) error-invalid-premium)
    (asserts! (>= (stx-get-balance buyer) sale-price) error-insufficient-collateral)
    
    (try! (stx-transfer? sale-price buyer tx-sender))
    
    (map-set options-registry
      { option-id: option-id }
      (merge option-data { holder: (some buyer) })
    )
    
    (map-set user-position-registry
      { user: buyer, option-id: option-id }
      { position-type: "long", entry-price: sale-price }
    )
    
    (ok true)
  )
)

;; Update market price (oracle function)
(define-public (update-price (asset (string-ascii 10)) (price uint))
  (begin
    (asserts! (is-eq tx-sender (var-get price-oracle)) error-not-authorized)
    (asserts! (> price u0) error-invalid-strike)
    
    (map-set market-price-registry
      { asset: asset }
      { price: price, last-updated: block-height }
    )
    
    (ok true)
  )
)

;; Calculate option value using Black-Scholes approximation
(define-private (calculate-option-value 
  (option-type-val uint) 
  (current-price uint) 
  (strike-price uint) 
  (time-to-expiry uint)
)
  (let
    (
      (intrinsic-value (if (is-eq option-type-val option-call)
        (if (> current-price strike-price) (- current-price strike-price) u0)
        (if (> strike-price current-price) (- strike-price current-price) u0)
      ))
      (time-value (/ (* time-to-expiry current-price) u10000))
    )
    (+ intrinsic-value time-value)
  )
)

;; Set oracle (admin function)
(define-public (set-oracle (new-oracle principal))
  (begin
    (var-set price-oracle new-oracle)
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-option (option-id uint))
  (map-get? options-registry { option-id: option-id })
)

(define-read-only (get-option-collateral (option-id uint))
  (map-get? option-collateral-registry { option-id: option-id })
)

(define-read-only (get-user-position (user principal) (option-id uint))
  (map-get? user-position-registry { user: user, option-id: option-id })
)

(define-read-only (get-market-price (asset (string-ascii 10)))
  (map-get? market-price-registry { asset: asset })
)

(define-read-only (get-exercise-history (option-id uint))
  (map-get? exercise-history-registry { option-id: option-id })
)

(define-read-only (get-option-count)
  (var-get next-option-id)
)

(define-read-only (get-oracle)
  (var-get price-oracle)
)

(define-read-only (is-option-in-money (option-id uint) (current-price uint))
  (match (map-get? options-registry { option-id: option-id })
    option-data
      (let
        (
          (strike (get strike-price option-data))
          (option-type-val (get option-type option-data))
        )
        (if (is-eq option-type-val option-call)
          (> current-price strike)
          (< current-price strike)
        )
      )
    false
  )
)

(define-read-only (calculate-payoff (option-id uint) (current-price uint))
  (match (map-get? options-registry { option-id: option-id })
    option-data
      (let
        (
          (strike (get strike-price option-data))
          (option-type-val (get option-type option-data))
          (premium (get premium option-data))
        )
        (if (is-eq option-type-val option-call)
          (if (> current-price strike)
            (- (- current-price strike) premium)
            (- u0 premium)
          )
          (if (< current-price strike)
            (- (- strike current-price) premium)
            (- u0 premium)
          )
        )
      )
    u0
  )
)

(define-read-only (get-time-to-expiry (option-id uint))
  (match (map-get? options-registry { option-id: option-id })
    option-data
      (if (> (get expiry-block option-data) block-height)
        (- (get expiry-block option-data) block-height)
        u0
      )
    u0
  )
)