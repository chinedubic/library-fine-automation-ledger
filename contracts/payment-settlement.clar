;; title: payment-settlement
;; version: 1.0.0
;; summary: Processes automatic fine payments using tokens or stablecoins
;; description: Handles payment processing, verification, and settlement for library fines.
;;              Supports multiple payment methods and maintains comprehensive payment history.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-insufficient-funds (err u202))
(define-constant err-invalid-amount (err u203))
(define-constant err-payment-failed (err u204))
(define-constant err-already-processed (err u205))
(define-constant err-invalid-payment-method (err u206))
(define-constant err-refund-failed (err u207))
(define-constant err-unauthorized (err u208))

;; Minimum payment amount (1 cent in micro-units)
(define-constant min-payment-amount u10000)

;; Maximum payment amount ($1000 in micro-units)
(define-constant max-payment-amount u1000000000)

;; Payment processing fee (2% in basis points: 200)
(define-constant processing-fee-bps u200)

;; data vars
(define-data-var next-payment-id uint u1)
(define-data-var total-payments-processed uint u0)
(define-data-var total-payment-volume uint u0)
(define-data-var total-refunds-issued uint u0)
(define-data-var contract-balance uint u0)

;; data maps

;; Payment records
(define-map payment-records
  { payment-id: uint }
  {
    payer: principal,
    fine-id: uint,
    amount: uint,
    payment-method: (string-ascii 50),
    processing-fee: uint,
    total-amount: uint,
    status: (string-ascii 20),
    transaction-hash: (optional (buff 32)),
    timestamp: uint,
    confirmed-at: (optional uint)
  }
)

;; Patron payment history
(define-map patron-payment-history
  { patron: principal, payment-id: uint }
  { processed: bool }
)

;; Fine payment mapping
(define-map fine-payment-map
  { fine-id: uint }
  {
    payment-id: uint,
    amount-paid: uint,
    paid-at: uint,
    fully-paid: bool
  }
)

;; Supported payment methods
(define-map supported-payment-methods
  { method-name: (string-ascii 50) }
  {
    active: bool,
    min-amount: uint,
    max-amount: uint
  }
)

;; Refund records
(define-map refund-records
  { refund-id: uint }
  {
    payment-id: uint,
    recipient: principal,
    amount: uint,
    reason: (string-ascii 200),
    status: (string-ascii 20),
    processed-at: uint
  }
)

;; Authorized payment processors
(define-map authorized-processors
  { processor: principal }
  { authorized: bool }
)

;; public functions

;; Process a fine payment
(define-public (process-payment
    (fine-id uint)
    (amount uint)
    (payment-method (string-ascii 50))
    (current-block uint))
  (let
    (
      (payment-id (var-get next-payment-id))
      (processing-fee (calculate-processing-fee amount))
      (total-amount (+ amount processing-fee))
    )
    ;; Validate payment amount
    (asserts! (>= amount min-payment-amount) err-invalid-amount)
    (asserts! (<= amount max-payment-amount) err-invalid-amount)
    
    ;; Verify payment method is supported
    (asserts! (is-payment-method-active payment-method) err-invalid-payment-method)
    
    ;; Check if fine already paid
    (asserts! (is-none (map-get? fine-payment-map { fine-id: fine-id })) err-already-processed)
    
    ;; Create payment record
    (map-set payment-records
      { payment-id: payment-id }
      {
        payer: tx-sender,
        fine-id: fine-id,
        amount: amount,
        payment-method: payment-method,
        processing-fee: processing-fee,
        total-amount: total-amount,
        status: "pending",
        transaction-hash: none,
        timestamp: current-block,
        confirmed-at: none
      }
    )
    
    ;; Link payment to patron
    (map-set patron-payment-history
      { patron: tx-sender, payment-id: payment-id }
      { processed: false }
    )
    
    ;; Update contract balance
    (var-set contract-balance (+ (var-get contract-balance) total-amount))
    
    ;; Increment payment ID
    (var-set next-payment-id (+ payment-id u1))
    
    (ok payment-id)
  )
)

;; Confirm payment (by authorized processor or owner)
(define-public (confirm-payment (payment-id uint) (tx-hash (buff 32)) (current-block uint))
  (let
    (
      (payment (unwrap! (map-get? payment-records { payment-id: payment-id }) err-not-found))
    )
    ;; Check authorization
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized-processor tx-sender)) err-unauthorized)
    
    ;; Verify payment is pending
    (asserts! (is-eq (get status payment) "pending") err-already-processed)
    
    ;; Update payment record
    (map-set payment-records
      { payment-id: payment-id }
      (merge payment {
        status: "confirmed",
        transaction-hash: (some tx-hash),
        confirmed-at: (some current-block)
      })
    )
    
    ;; Map fine to payment
    (map-set fine-payment-map
      { fine-id: (get fine-id payment) }
      {
        payment-id: payment-id,
        amount-paid: (get amount payment),
        paid-at: current-block,
        fully-paid: true
      }
    )
    
    ;; Update patron payment history
    (map-set patron-payment-history
      { patron: (get payer payment), payment-id: payment-id }
      { processed: true }
    )
    
    ;; Update statistics
    (var-set total-payments-processed (+ (var-get total-payments-processed) u1))
    (var-set total-payment-volume (+ (var-get total-payment-volume) (get amount payment)))
    
    (ok true)
  )
)

;; Issue refund for overpayment or error
(define-public (issue-refund
    (payment-id uint)
    (refund-amount uint)
    (reason (string-ascii 200))
    (current-block uint))
  (let
    (
      (payment (unwrap! (map-get? payment-records { payment-id: payment-id }) err-not-found))
      (refund-id (var-get total-refunds-issued))
    )
    ;; Only owner can issue refunds
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Verify payment is confirmed
    (asserts! (is-eq (get status payment) "confirmed") err-payment-failed)
    
    ;; Validate refund amount
    (asserts! (<= refund-amount (get total-amount payment)) err-invalid-amount)
    (asserts! (<= refund-amount (var-get contract-balance)) err-insufficient-funds)
    
    ;; Create refund record
    (map-set refund-records
      { refund-id: refund-id }
      {
        payment-id: payment-id,
        recipient: (get payer payment),
        amount: refund-amount,
        reason: reason,
        status: "processed",
        processed-at: current-block
      }
    )
    
    ;; Update contract balance
    (var-set contract-balance (- (var-get contract-balance) refund-amount))
    (var-set total-refunds-issued (+ refund-id u1))
    
    (ok refund-id)
  )
)

;; Add supported payment method
(define-public (add-payment-method
    (method-name (string-ascii 50))
    (min-amount uint)
    (max-amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (< min-amount max-amount) err-invalid-amount)
    (ok (map-set supported-payment-methods
      { method-name: method-name }
      {
        active: true,
        min-amount: min-amount,
        max-amount: max-amount
      }
    ))
  )
)

;; Disable payment method
(define-public (disable-payment-method (method-name (string-ascii 50)))
  (let
    (
      (method (unwrap! (map-get? supported-payment-methods { method-name: method-name }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set supported-payment-methods
      { method-name: method-name }
      (merge method { active: false })
    ))
  )
)

;; Add authorized payment processor
(define-public (add-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors { processor: processor } { authorized: true }))
  )
)

;; Remove authorized payment processor
(define-public (remove-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-processors { processor: processor } { authorized: false }))
  )
)

;; Withdraw funds (owner only)
(define-public (withdraw-funds (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get contract-balance)) err-insufficient-funds)
    (var-set contract-balance (- (var-get contract-balance) amount))
    (ok true)
  )
)

;; read only functions

;; Get payment details
(define-read-only (get-payment-details (payment-id uint))
  (map-get? payment-records { payment-id: payment-id })
)

;; Check if fine has been paid
(define-read-only (is-fine-paid (fine-id uint))
  (is-some (map-get? fine-payment-map { fine-id: fine-id }))
)

;; Get fine payment info
(define-read-only (get-fine-payment (fine-id uint))
  (map-get? fine-payment-map { fine-id: fine-id })
)

;; Check if payment method is active
(define-read-only (is-payment-method-active (method-name (string-ascii 50)))
  (default-to false (get active (map-get? supported-payment-methods { method-name: method-name })))
)

;; Get payment method details
(define-read-only (get-payment-method-details (method-name (string-ascii 50)))
  (map-get? supported-payment-methods { method-name: method-name })
)

;; Get total payments processed
(define-read-only (get-total-payments-processed)
  (ok (var-get total-payments-processed))
)

;; Get total payment volume
(define-read-only (get-total-payment-volume)
  (ok (var-get total-payment-volume))
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (ok (var-get contract-balance))
)

;; Get refund details
(define-read-only (get-refund-details (refund-id uint))
  (map-get? refund-records { refund-id: refund-id })
)

;; Check if processor is authorized
(define-read-only (is-authorized-processor (processor principal))
  (default-to false (get authorized (map-get? authorized-processors { processor: processor })))
)

;; Check if patron has payment
(define-read-only (has-patron-payment (patron principal) (payment-id uint))
  (default-to false (get processed (map-get? patron-payment-history { patron: patron, payment-id: payment-id })))
)

;; private functions

;; Calculate processing fee (2% of amount)
(define-private (calculate-processing-fee (amount uint))
  (/ (* amount processing-fee-bps) u10000)
)

;; Verify sufficient contract balance
(define-private (has-sufficient-balance (amount uint))
  (>= (var-get contract-balance) amount)
)

