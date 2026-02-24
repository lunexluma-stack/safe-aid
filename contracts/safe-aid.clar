;; SafeAid - Blockchain Micro-Insurance for Refugees
;; A decentralized insurance platform providing financial protection for vulnerable populations

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-policy-inactive (err u105))
(define-constant err-policy-expired (err u106))
(define-constant err-claim-already-exists (err u107))
(define-constant err-claim-not-pending (err u108))
(define-constant err-invalid-coverage-type (err u109))
(define-constant err-payment-overdue (err u110))
(define-constant err-already-claimed (err u111))
(define-constant err-claim-amount-exceeds-coverage (err u112))

;; Data Variables
(define-data-var policy-nonce uint u0)
(define-data-var claim-nonce uint u0)
(define-data-var total-pool-balance uint u0)
(define-data-var total-policies-issued uint u0)
(define-data-var total-claims-paid uint u0)
(define-data-var total-premiums-collected uint u0)

;; Policy Status Types
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-claimed u3)
(define-constant status-cancelled u4)

;; Claim Status Types
(define-constant claim-submitted u1)
(define-constant claim-under-review u2)
(define-constant claim-approved u3)
(define-constant claim-rejected u4)
(define-constant claim-paid u5)

;; Data Maps
(define-map policies
  { policy-id: uint }
  {
    holder: principal,
    coverage-amount: uint,
    premium-amount: uint,
    payment-frequency: uint,
    coverage-type: (string-ascii 50),
    status: uint,
    created-at: uint,
    last-payment: uint,
    next-payment-due: uint,
    total-paid: uint,
    beneficiary: (optional principal),
    claim-count: uint
  }
)

(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    amount: uint,
    status: uint,
    description: (string-ascii 500),
    submitted-at: uint,
    reviewed-at: (optional uint),
    approved-at: (optional uint),
    paid-at: (optional uint),
    reviewer: (optional principal)
  }
)

(define-map user-policies
  { user: principal }
  { policy-ids: (list 100 uint) }
)

(define-map user-claims
  { user: principal }
  { claim-ids: (list 100 uint) }
)

(define-map pool-contributions
  { contributor: principal }
  { total-contributed: uint, contribution-count: uint }
)

(define-map beneficiary-info
  { policy-id: uint }
  {
    beneficiary: principal,
    relationship: (string-ascii 50),
    contact-info: (string-ascii 200)
  }
)

;; Read-only functions
(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-claim (claim-id uint))
  (map-get? claims { claim-id: claim-id })
)

(define-read-only (get-user-policies (user principal))
  (default-to 
    { policy-ids: (list) }
    (map-get? user-policies { user: user })
  )
)

(define-read-only (get-user-claims (user principal))
  (default-to
    { claim-ids: (list) }
    (map-get? user-claims { user: user })
  )
)

(define-read-only (get-pool-balance)
  (var-get total-pool-balance)
)

(define-read-only (get-total-policies)
  (var-get total-policies-issued)
)

(define-read-only (get-total-claims-paid)
  (var-get total-claims-paid)
)

(define-read-only (get-total-premiums-collected)
  (var-get total-premiums-collected)
)

(define-read-only (get-policy-nonce)
  (var-get policy-nonce)
)

(define-read-only (get-claim-nonce)
  (var-get claim-nonce)
)

(define-read-only (get-beneficiary-info (policy-id uint))
  (map-get? beneficiary-info { policy-id: policy-id })
)

(define-read-only (get-pool-contribution (contributor principal))
  (default-to
    { total-contributed: u0, contribution-count: u0 }
    (map-get? pool-contributions { contributor: contributor })
  )
)

(define-read-only (is-policy-active (policy-id uint))
  (match (get-policy policy-id)
    policy (is-eq (get status policy) status-active)
    false
  )
)

(define-read-only (is-payment-overdue (policy-id uint))
  (match (get-policy policy-id)
    policy 
      (and 
        (is-eq (get status policy) status-active)
        (> stacks-block-height (get next-payment-due policy))
      )
    false
  )
)

;; Private functions
(define-private (add-policy-to-user (user principal) (policy-id uint))
  (let
    (
      (current-policies (get policy-ids (get-user-policies user)))
    )
    (map-set user-policies
      { user: user }
      { policy-ids: (unwrap-panic (as-max-len? (append current-policies policy-id) u100)) }
    )
  )
)

(define-private (add-claim-to-user (user principal) (claim-id uint))
  (let
    (
      (current-claims (get claim-ids (get-user-claims user)))
    )
    (map-set user-claims
      { user: user }
      { claim-ids: (unwrap-panic (as-max-len? (append current-claims claim-id) u100)) }
    )
  )
)

;; Public functions

;; Create a new insurance policy
(define-public (create-policy 
    (coverage-amount uint) 
    (premium-amount uint) 
    (payment-frequency uint)
    (coverage-type (string-ascii 50))
  )
  (let
    (
      (policy-id (+ (var-get policy-nonce) u1))
      (current-height stacks-block-height)
    )
    (asserts! (> coverage-amount u0) err-invalid-amount)
    (asserts! (> premium-amount u0) err-invalid-amount)
    (asserts! (> payment-frequency u0) err-invalid-amount)
    
    (map-set policies
      { policy-id: policy-id }
      {
        holder: tx-sender,
        coverage-amount: coverage-amount,
        premium-amount: premium-amount,
        payment-frequency: payment-frequency,
        coverage-type: coverage-type,
        status: status-active,
        created-at: current-height,
        last-payment: current-height,
        next-payment-due: (+ current-height payment-frequency),
        total-paid: u0,
        beneficiary: none,
        claim-count: u0
      }
    )
    
    (add-policy-to-user tx-sender policy-id)
    (var-set policy-nonce policy-id)
    (var-set total-policies-issued (+ (var-get total-policies-issued) u1))
    (ok policy-id)
  )
)

;; Pay premium for an existing policy
(define-public (pay-premium (policy-id uint))
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
      (premium (get premium-amount policy))
    )
    (asserts! (is-eq (get holder policy) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status policy) status-active) err-policy-inactive)
    
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        last-payment: stacks-block-height,
        next-payment-due: (+ stacks-block-height (get payment-frequency policy)),
        total-paid: (+ (get total-paid policy) premium)
      })
    )
    
    (var-set total-pool-balance (+ (var-get total-pool-balance) premium))
    (var-set total-premiums-collected (+ (var-get total-premiums-collected) premium))
    (ok true)
  )
)

;; Submit a claim for a policy
(define-public (submit-claim 
    (policy-id uint) 
    (claim-amount uint) 
    (description (string-ascii 500))
  )
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
      (claim-id (+ (var-get claim-nonce) u1))
    )
    (asserts! (is-eq (get holder policy) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status policy) status-active) err-policy-inactive)
    (asserts! (> claim-amount u0) err-invalid-amount)
    (asserts! (<= claim-amount (get coverage-amount policy)) err-claim-amount-exceeds-coverage)
    (asserts! (not (is-payment-overdue policy-id)) err-payment-overdue)
    
    (map-set claims
      { claim-id: claim-id }
      {
        policy-id: policy-id,
        claimant: tx-sender,
        amount: claim-amount,
        status: claim-submitted,
        description: description,
        submitted-at: stacks-block-height,
        reviewed-at: none,
        approved-at: none,
        paid-at: none,
        reviewer: none
      }
    )
    
    (add-claim-to-user tx-sender claim-id)
    (var-set claim-nonce claim-id)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy {
        claim-count: (+ (get claim-count policy) u1)
      })
    )
    
    (ok claim-id)
  )
)

;; Review a submitted claim (admin only)
(define-public (review-claim (claim-id uint) (approved bool))
  (let
    (
      (claim (unwrap! (get-claim claim-id) err-not-found))
      (new-status (if approved claim-approved claim-rejected))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status claim) claim-submitted) err-claim-not-pending)
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: new-status,
        reviewed-at: (some stacks-block-height),
        approved-at: (if approved (some stacks-block-height) none),
        reviewer: (some tx-sender)
      })
    )
    (ok approved)
  )
)

;; Process approved claim payment (admin only)
(define-public (pay-claim (claim-id uint))
  (let
    (
      (claim (unwrap! (get-claim claim-id) err-not-found))
      (policy (unwrap! (get-policy (get policy-id claim)) err-not-found))
      (claim-amount (get amount claim))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status claim) claim-approved) err-claim-not-pending)
    (asserts! (>= (var-get total-pool-balance) claim-amount) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? claim-amount tx-sender (get claimant claim))))
    
    (map-set claims
      { claim-id: claim-id }
      (merge claim {
        status: claim-paid,
        paid-at: (some stacks-block-height)
      })
    )
    
    (map-set policies
      { policy-id: (get policy-id claim) }
      (merge policy {
        status: status-claimed
      })
    )
    
    (var-set total-pool-balance (- (var-get total-pool-balance) claim-amount))
    (var-set total-claims-paid (+ (var-get total-claims-paid) claim-amount))
    (ok true)
  )
)

;; Add beneficiary to a policy
(define-public (set-beneficiary 
    (policy-id uint) 
    (beneficiary principal) 
    (relationship (string-ascii 50))
    (contact-info (string-ascii 200))
  )
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
    )
    (asserts! (is-eq (get holder policy) tx-sender) err-unauthorized)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy { beneficiary: (some beneficiary) })
    )
    
    (map-set beneficiary-info
      { policy-id: policy-id }
      {
        beneficiary: beneficiary,
        relationship: relationship,
        contact-info: contact-info
      }
    )
    (ok true)
  )
)

;; Contribute to the insurance pool
(define-public (contribute-to-pool (amount uint))
  (let
    (
      (current-contribution (get-pool-contribution tx-sender))
    )
    (asserts! (> amount u0) err-invalid-amount)
    
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    (map-set pool-contributions
      { contributor: tx-sender }
      {
        total-contributed: (+ (get total-contributed current-contribution) amount),
        contribution-count: (+ (get contribution-count current-contribution) u1)
      }
    )
    
    (var-set total-pool-balance (+ (var-get total-pool-balance) amount))
    (ok true)
  )
)

;; Cancel a policy (holder only)
(define-public (cancel-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
    )
    (asserts! (is-eq (get holder policy) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status policy) status-active) err-policy-inactive)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy { status: status-cancelled })
    )
    (ok true)
  )
)

;; Expire overdue policies (admin only)
(define-public (expire-policy (policy-id uint))
  (let
    (
      (policy (unwrap! (get-policy policy-id) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-payment-overdue policy-id) err-payment-overdue)
    
    (map-set policies
      { policy-id: policy-id }
      (merge policy { status: status-expired })
    )
    (ok true)
  )
)

;; Emergency withdrawal (admin only, for contract management)
(define-public (emergency-withdraw (amount uint) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (<= amount (var-get total-pool-balance)) err-insufficient-funds)
    
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))
    (var-set total-pool-balance (- (var-get total-pool-balance) amount))
    (ok true)
  )
)

;; title: safe-aid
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

