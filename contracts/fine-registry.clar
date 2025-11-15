;; title: fine-registry
;; version: 1.0.0
;; summary: Tracks overdue items and associated penalties
;; description: Manages registration of overdue library items, calculates fines based on duration,
;;              and maintains a comprehensive ledger of patron fine accounts.

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-paid (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-status (err u106))

;; Default fine rate: 50 cents per day (in micro-units: 500000)
(define-constant default-fine-rate u500000)

;; Grace period in days before fines start accruing
(define-constant grace-period-days u3)

;; Maximum fine cap (in micro-units: $50.00)
(define-constant max-fine-amount u50000000)

;; data vars
(define-data-var next-fine-id uint u1)
(define-data-var total-fines-collected uint u0)
(define-data-var total-active-fines uint u0)
(define-data-var current-fine-rate uint default-fine-rate)

;; data maps

;; Main fine records map
(define-map fine-records
  { fine-id: uint }
  {
    patron: principal,
    item-id: (string-ascii 100),
    item-type: (string-ascii 50),
    checkout-date: uint,
    due-date: uint,
    return-date: (optional uint),
    days-overdue: uint,
    fine-amount: uint,
    status: (string-ascii 20),
    created-at: uint,
    updated-at: uint
  }
)

;; Patron account summary
(define-map patron-accounts
  { patron: principal }
  {
    total-fines: uint,
    paid-fines: uint,
    pending-fines: uint,
    total-items: uint,
    last-activity: uint
  }
)

;; Map patron to their fine IDs
(define-map patron-fine-ids
  { patron: principal, fine-id: uint }
  { active: bool }
)

;; Authorized librarians who can register fines
(define-map authorized-librarians
  { librarian: principal }
  { authorized: bool }
)

;; public functions

;; Register a new overdue item and calculate fine
(define-public (register-overdue-item 
    (patron principal)
    (item-id (string-ascii 100))
    (item-type (string-ascii 50))
    (checkout-date uint)
    (due-date uint)
    (current-block uint))
  (let
    (
      (fine-id (var-get next-fine-id))
      (days-overdue (calculate-days-overdue due-date current-block))
      (fine-amount (calculate-fine-amount days-overdue))
    )
    ;; Check authorization
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized-librarian tx-sender)) err-unauthorized)
    
    ;; Validate inputs
    (asserts! (> days-overdue grace-period-days) err-invalid-amount)
    
    ;; Create fine record
    (map-set fine-records
      { fine-id: fine-id }
      {
        patron: patron,
        item-id: item-id,
        item-type: item-type,
        checkout-date: checkout-date,
        due-date: due-date,
        return-date: none,
        days-overdue: days-overdue,
        fine-amount: fine-amount,
        status: "pending",
        created-at: current-block,
        updated-at: current-block
      }
    )
    
    ;; Link fine to patron
    (map-set patron-fine-ids
      { patron: patron, fine-id: fine-id }
      { active: true }
    )
    
    ;; Update patron account
    (update-patron-account patron fine-amount current-block)
    
    ;; Increment counters
    (var-set next-fine-id (+ fine-id u1))
    (var-set total-active-fines (+ (var-get total-active-fines) u1))
    
    (ok fine-id)
  )
)

;; Update fine status when paid
(define-public (mark-fine-paid (fine-id uint) (payment-block uint))
  (let
    (
      (fine (unwrap! (map-get? fine-records { fine-id: fine-id }) err-not-found))
    )
    ;; Check authorization
    (asserts! (or (is-eq tx-sender contract-owner) (is-authorized-librarian tx-sender)) err-unauthorized)
    
    ;; Verify fine is pending
    (asserts! (is-eq (get status fine) "pending") err-already-paid)
    
    ;; Update fine record
    (map-set fine-records
      { fine-id: fine-id }
      (merge fine {
        status: "paid",
        updated-at: payment-block
      })
    )
    
    ;; Update totals
    (var-set total-fines-collected (+ (var-get total-fines-collected) (get fine-amount fine)))
    (var-set total-active-fines (- (var-get total-active-fines) u1))
    
    (ok true)
  )
)

;; Waive a fine (admin only)
(define-public (waive-fine (fine-id uint) (reason (string-ascii 200)) (current-block uint))
  (let
    (
      (fine (unwrap! (map-get? fine-records { fine-id: fine-id }) err-not-found))
    )
    ;; Only contract owner can waive fines
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    ;; Verify fine is pending
    (asserts! (is-eq (get status fine) "pending") err-invalid-status)
    
    ;; Update fine record
    (map-set fine-records
      { fine-id: fine-id }
      (merge fine {
        status: "waived",
        updated-at: current-block
      })
    )
    
    ;; Update totals
    (var-set total-active-fines (- (var-get total-active-fines) u1))
    
    (ok true)
  )
)

;; Add authorized librarian
(define-public (add-librarian (librarian principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-librarians { librarian: librarian } { authorized: true }))
  )
)

;; Remove authorized librarian
(define-public (remove-librarian (librarian principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-librarians { librarian: librarian } { authorized: false }))
  )
)

;; Update fine rate (admin only)
(define-public (update-fine-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> new-rate u0) err-invalid-amount)
    (ok (var-set current-fine-rate new-rate))
  )
)

;; read only functions

;; Get fine details by ID
(define-read-only (get-fine-details (fine-id uint))
  (map-get? fine-records { fine-id: fine-id })
)

;; Get patron account summary
(define-read-only (get-patron-account (patron principal))
  (map-get? patron-accounts { patron: patron })
)

;; Check if fine exists for patron
(define-read-only (has-patron-fine (patron principal) (fine-id uint))
  (default-to false (get active (map-get? patron-fine-ids { patron: patron, fine-id: fine-id })))
)

;; Get current fine rate
(define-read-only (get-current-fine-rate)
  (ok (var-get current-fine-rate))
)

;; Get total fines collected
(define-read-only (get-total-fines-collected)
  (ok (var-get total-fines-collected))
)

;; Get total active fines
(define-read-only (get-total-active-fines)
  (ok (var-get total-active-fines))
)

;; Check if librarian is authorized
(define-read-only (is-authorized-librarian (librarian principal))
  (default-to false (get authorized (map-get? authorized-librarians { librarian: librarian })))
)

;; Calculate current fine for an overdue item
(define-read-only (calculate-current-fine (due-date uint) (current-block uint))
  (let
    (
      (days-overdue (calculate-days-overdue due-date current-block))
    )
    (ok (calculate-fine-amount days-overdue))
  )
)

;; private functions

;; Calculate days overdue (simplified: using blocks as days)
(define-private (calculate-days-overdue (due-date uint) (current-block uint))
  (if (> current-block due-date)
    (- current-block due-date)
    u0
  )
)

;; Calculate fine amount based on days overdue
(define-private (calculate-fine-amount (days-overdue uint))
  (let
    (
      (billable-days (if (> days-overdue grace-period-days)
                       (- days-overdue grace-period-days)
                       u0))
      (calculated-fine (* billable-days (var-get current-fine-rate)))
    )
    ;; Cap fine at maximum amount
    (if (> calculated-fine max-fine-amount)
      max-fine-amount
      calculated-fine
    )
  )
)

;; Update patron account summary
(define-private (update-patron-account (patron principal) (fine-amount uint) (current-block uint))
  (let
    (
      (current-account (default-to
        { total-fines: u0, paid-fines: u0, pending-fines: u0, total-items: u0, last-activity: u0 }
        (map-get? patron-accounts { patron: patron })
      ))
    )
    (map-set patron-accounts
      { patron: patron }
      {
        total-fines: (+ (get total-fines current-account) fine-amount),
        paid-fines: (get paid-fines current-account),
        pending-fines: (+ (get pending-fines current-account) fine-amount),
        total-items: (+ (get total-items current-account) u1),
        last-activity: current-block
      }
    )
  )
)

