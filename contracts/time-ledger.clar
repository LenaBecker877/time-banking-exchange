;; time-ledger.clar
;; Core contract for time banking system managing time credits and service exchanges

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-insufficient-balance (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-service-not-available (err u106))
(define-constant err-invalid-rating (err u107))

;; Data Variables
(define-data-var next-member-id uint u1)
(define-data-var next-service-id uint u1)
(define-data-var next-transaction-id uint u1)
(define-data-var total-hours-exchanged uint u0)

;; Data Maps
(define-map members
  principal
  {
    member-id: uint,
    credits-earned: uint,
    credits-spent: uint,
    active: bool,
    join-block: uint
  }
)

(define-map member-skills
  { member: principal, skill-index: uint }
  { skill-name: (string-ascii 50), available: bool }
)

(define-map services
  uint
  {
    provider: principal,
    requester: principal,
    skill-required: (string-ascii 50),
    hours: uint,
    status: (string-ascii 20),
    created-block: uint,
    completed-block: (optional uint)
  }
)

(define-map transactions
  uint
  {
    from: principal,
    to: principal,
    amount: uint,
    transaction-type: (string-ascii 20),
    service-id: (optional uint),
    block-height: uint
  }
)

(define-map service-ratings
  { service-id: uint }
  { rating: uint, review: (string-ascii 200), rated-by: principal }
)

;; Read-only functions
(define-read-only (get-member-info (member principal))
  (ok (map-get? members member))
)

(define-read-only (get-member-balance (member principal))
  (match (map-get? members member)
    member-data (ok (- (get credits-earned member-data) (get credits-spent member-data)))
    err-not-found
  )
)

(define-read-only (get-service (service-id uint))
  (ok (map-get? services service-id))
)

(define-read-only (get-transaction (tx-id uint))
  (ok (map-get? transactions tx-id))
)

(define-read-only (get-member-skill (member principal) (skill-index uint))
  (ok (map-get? member-skills { member: member, skill-index: skill-index }))
)

(define-read-only (get-service-rating (service-id uint))
  (ok (map-get? service-ratings { service-id: service-id }))
)

(define-read-only (get-total-hours-exchanged)
  (ok (var-get total-hours-exchanged))
)

;; Public functions
(define-public (register-member)
  (let
    (
      (member-id (var-get next-member-id))
    )
    (asserts! (is-none (map-get? members tx-sender)) err-already-exists)
    (map-set members tx-sender {
      member-id: member-id,
      credits-earned: u0,
      credits-spent: u0,
      active: true,
      join-block: stacks-block-height
    })
    (var-set next-member-id (+ member-id u1))
    (ok member-id)
  )
)

(define-public (add-skill (skill-name (string-ascii 50)) (skill-index uint))
  (begin
    (asserts! (is-some (map-get? members tx-sender)) err-not-found)
    (map-set member-skills
      { member: tx-sender, skill-index: skill-index }
      { skill-name: skill-name, available: true }
    )
    (ok true)
  )
)

(define-public (toggle-skill-availability (skill-index uint))
  (let
    (
      (skill-data (unwrap! (map-get? member-skills { member: tx-sender, skill-index: skill-index }) err-not-found))
    )
    (map-set member-skills
      { member: tx-sender, skill-index: skill-index }
      { skill-name: (get skill-name skill-data), available: (not (get available skill-data)) }
    )
    (ok true)
  )
)

(define-public (request-service (provider principal) (skill-required (string-ascii 50)) (hours uint))
  (let
    (
      (service-id (var-get next-service-id))
    )
    (asserts! (is-some (map-get? members tx-sender)) err-not-found)
    (asserts! (is-some (map-get? members provider)) err-not-found)
    (asserts! (> hours u0) err-invalid-amount)
    (map-set services service-id {
      provider: provider,
      requester: tx-sender,
      skill-required: skill-required,
      hours: hours,
      status: "pending",
      created-block: stacks-block-height,
      completed-block: none
    })
    (var-set next-service-id (+ service-id u1))
    (ok service-id)
  )
)

(define-public (accept-service (service-id uint))
  (let
    (
      (service-data (unwrap! (map-get? services service-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get provider service-data)) err-unauthorized)
    (asserts! (is-eq (get status service-data) "pending") err-service-not-available)
    (map-set services service-id (merge service-data { status: "accepted" }))
    (ok true)
  )
)

(define-public (complete-service (service-id uint))
  (let
    (
      (service-data (unwrap! (map-get? services service-id) err-not-found))
      (provider (get provider service-data))
      (requester (get requester service-data))
      (hours (get hours service-data))
      (provider-data (unwrap! (map-get? members provider) err-not-found))
      (requester-data (unwrap! (map-get? members requester) err-not-found))
      (tx-id (var-get next-transaction-id))
    )
    (asserts! (is-eq tx-sender requester) err-unauthorized)
    (asserts! (is-eq (get status service-data) "accepted") err-service-not-available)
    (asserts! (>= (- (get credits-earned requester-data) (get credits-spent requester-data)) hours) err-insufficient-balance)
    
    ;; Update service status
    (map-set services service-id (merge service-data { 
      status: "completed",
      completed-block: (some stacks-block-height)
    }))
    
    ;; Update provider credits (earned)
    (map-set members provider (merge provider-data {
      credits-earned: (+ (get credits-earned provider-data) hours)
    }))
    
    ;; Update requester credits (spent)
    (map-set members requester (merge requester-data {
      credits-spent: (+ (get credits-spent requester-data) hours)
    }))
    
    ;; Record transaction
    (map-set transactions tx-id {
      from: requester,
      to: provider,
      amount: hours,
      transaction-type: "service-payment",
      service-id: (some service-id),
      block-height: stacks-block-height
    })
    
    (var-set next-transaction-id (+ tx-id u1))
    (var-set total-hours-exchanged (+ (var-get total-hours-exchanged) hours))
    (ok true)
  )
)

(define-public (gift-credits (recipient principal) (amount uint))
  (let
    (
      (sender-data (unwrap! (map-get? members tx-sender) err-not-found))
      (recipient-data (unwrap! (map-get? members recipient) err-not-found))
      (sender-balance (- (get credits-earned sender-data) (get credits-spent sender-data)))
      (tx-id (var-get next-transaction-id))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (>= sender-balance amount) err-insufficient-balance)
    
    ;; Update sender credits
    (map-set members tx-sender (merge sender-data {
      credits-spent: (+ (get credits-spent sender-data) amount)
    }))
    
    ;; Update recipient credits
    (map-set members recipient (merge recipient-data {
      credits-earned: (+ (get credits-earned recipient-data) amount)
    }))
    
    ;; Record transaction
    (map-set transactions tx-id {
      from: tx-sender,
      to: recipient,
      amount: amount,
      transaction-type: "gift",
      service-id: none,
      block-height: stacks-block-height
    })
    
    (var-set next-transaction-id (+ tx-id u1))
    (ok true)
  )
)

(define-public (rate-service (service-id uint) (rating uint) (review (string-ascii 200)))
  (let
    (
      (service-data (unwrap! (map-get? services service-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get requester service-data)) err-unauthorized)
    (asserts! (is-eq (get status service-data) "completed") err-service-not-available)
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
    
    (map-set service-ratings
      { service-id: service-id }
      { rating: rating, review: review, rated-by: tx-sender }
    )
    (ok true)
  )
)

(define-public (deactivate-member)
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-found))
    )
    (map-set members tx-sender (merge member-data { active: false }))
    (ok true)
  )
)

(define-public (reactivate-member)
  (let
    (
      (member-data (unwrap! (map-get? members tx-sender) err-not-found))
    )
    (map-set members tx-sender (merge member-data { active: true }))
    (ok true)
  )
)

;; title: time-ledger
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

