;; community-coordinator.clar
;; Manages community engagement, reputation, events, and governance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-invalid-input (err u203))
(define-constant err-already-exists (err u204))
(define-constant err-not-member (err u205))
(define-constant err-invalid-status (err u206))
(define-constant err-project-full (err u207))

;; Data Variables
(define-data-var next-project-id uint u1)
(define-data-var next-event-id uint u1)
(define-data-var next-dispute-id uint u1)
(define-data-var total-members-onboarded uint u0)
(define-data-var total-projects-completed uint u0)

;; Data Maps
(define-map community-projects
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    coordinator: principal,
    total-hours-needed: uint,
    hours-contributed: uint,
    status: (string-ascii 20),
    max-participants: uint,
    participant-count: uint,
    created-block: uint,
    completed-block: (optional uint)
  }
)

(define-map project-participants
  { project-id: uint, participant: principal }
  { hours-contributed: uint, joined-block: uint }
)

(define-map member-reputation
  principal
  {
    total-reviews: uint,
    average-rating: uint,
    services-provided: uint,
    services-received: uint,
    projects-participated: uint,
    disputes-resolved: uint
  }
)

(define-map community-events
  uint
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    organizer: principal,
    event-type: (string-ascii 50),
    scheduled-block: uint,
    max-attendees: uint,
    attendee-count: uint,
    status: (string-ascii 20)
  }
)

(define-map event-attendees
  { event-id: uint, attendee: principal }
  { registered-block: uint, attended: bool }
)

(define-map disputes
  uint
  {
    complainant: principal,
    respondent: principal,
    description: (string-ascii 500),
    status: (string-ascii 20),
    mediator: (optional principal),
    resolution: (optional (string-ascii 500)),
    created-block: uint,
    resolved-block: (optional uint)
  }
)

(define-map onboarding-status
  principal
  {
    orientation-completed: bool,
    mentor: (optional principal),
    onboarded-block: uint,
    training-modules: uint
  }
)

(define-map community-metrics
  (string-ascii 50)
  uint
)

;; Read-only functions
(define-read-only (get-project (project-id uint))
  (ok (map-get? community-projects project-id))
)

(define-read-only (get-project-participant (project-id uint) (participant principal))
  (ok (map-get? project-participants { project-id: project-id, participant: participant }))
)

(define-read-only (get-member-reputation (member principal))
  (ok (map-get? member-reputation member))
)

(define-read-only (get-event (event-id uint))
  (ok (map-get? community-events event-id))
)

(define-read-only (get-event-attendee (event-id uint) (attendee principal))
  (ok (map-get? event-attendees { event-id: event-id, attendee: attendee }))
)

(define-read-only (get-dispute (dispute-id uint))
  (ok (map-get? disputes dispute-id))
)

(define-read-only (get-onboarding-status (member principal))
  (ok (map-get? onboarding-status member))
)

(define-read-only (get-community-metric (metric-name (string-ascii 50)))
  (ok (map-get? community-metrics metric-name))
)

(define-read-only (get-total-projects-completed)
  (ok (var-get total-projects-completed))
)

;; Public functions
(define-public (create-project (title (string-ascii 100)) (description (string-ascii 500)) (total-hours uint) (max-participants uint))
  (let
    (
      (project-id (var-get next-project-id))
    )
    (asserts! (> total-hours u0) err-invalid-input)
    (asserts! (> max-participants u0) err-invalid-input)
    (map-set community-projects project-id {
      title: title,
      description: description,
      coordinator: tx-sender,
      total-hours-needed: total-hours,
      hours-contributed: u0,
      status: "open",
      max-participants: max-participants,
      participant-count: u0,
      created-block: stacks-block-height,
      completed-block: none
    })
    (var-set next-project-id (+ project-id u1))
    (ok project-id)
  )
)

(define-public (join-project (project-id uint))
  (let
    (
      (project-data (unwrap! (map-get? community-projects project-id) err-not-found))
    )
    (asserts! (is-eq (get status project-data) "open") err-invalid-status)
    (asserts! (< (get participant-count project-data) (get max-participants project-data)) err-project-full)
    (asserts! (is-none (map-get? project-participants { project-id: project-id, participant: tx-sender })) err-already-exists)
    
    (map-set project-participants
      { project-id: project-id, participant: tx-sender }
      { hours-contributed: u0, joined-block: stacks-block-height }
    )
    
    (map-set community-projects project-id (merge project-data {
      participant-count: (+ (get participant-count project-data) u1)
    }))
    (ok true)
  )
)

(define-public (contribute-hours (project-id uint) (hours uint))
  (let
    (
      (project-data (unwrap! (map-get? community-projects project-id) err-not-found))
      (participant-data (unwrap! (map-get? project-participants { project-id: project-id, participant: tx-sender }) err-not-member))
    )
    (asserts! (> hours u0) err-invalid-input)
    (asserts! (is-eq (get status project-data) "open") err-invalid-status)
    
    (map-set project-participants
      { project-id: project-id, participant: tx-sender }
      (merge participant-data { hours-contributed: (+ (get hours-contributed participant-data) hours) })
    )
    
    (map-set community-projects project-id (merge project-data {
      hours-contributed: (+ (get hours-contributed project-data) hours)
    }))
    
    ;; Update member reputation
    (match (map-get? member-reputation tx-sender)
      rep-data (map-set member-reputation tx-sender (merge rep-data {
        projects-participated: (+ (get projects-participated rep-data) u1)
      }))
      (map-set member-reputation tx-sender {
        total-reviews: u0,
        average-rating: u0,
        services-provided: u0,
        services-received: u0,
        projects-participated: u1,
        disputes-resolved: u0
      })
    )
    (ok true)
  )
)

(define-public (complete-project (project-id uint))
  (let
    (
      (project-data (unwrap! (map-get? community-projects project-id) err-not-found))
    )
    (asserts! (is-eq tx-sender (get coordinator project-data)) err-unauthorized)
    (asserts! (is-eq (get status project-data) "open") err-invalid-status)
    
    (map-set community-projects project-id (merge project-data {
      status: "completed",
      completed-block: (some stacks-block-height)
    }))
    
    (var-set total-projects-completed (+ (var-get total-projects-completed) u1))
    (ok true)
  )
)

(define-public (create-event (title (string-ascii 100)) (description (string-ascii 500)) (event-type (string-ascii 50)) (scheduled-block uint) (max-attendees uint))
  (let
    (
      (event-id (var-get next-event-id))
    )
    (asserts! (> scheduled-block stacks-block-height) err-invalid-input)
    (asserts! (> max-attendees u0) err-invalid-input)
    
    (map-set community-events event-id {
      title: title,
      description: description,
      organizer: tx-sender,
      event-type: event-type,
      scheduled-block: scheduled-block,
      max-attendees: max-attendees,
      attendee-count: u0,
      status: "upcoming"
    })
    
    (var-set next-event-id (+ event-id u1))
    (ok event-id)
  )
)

(define-public (register-for-event (event-id uint))
  (let
    (
      (event-data (unwrap! (map-get? community-events event-id) err-not-found))
    )
    (asserts! (is-eq (get status event-data) "upcoming") err-invalid-status)
    (asserts! (< (get attendee-count event-data) (get max-attendees event-data)) err-project-full)
    (asserts! (is-none (map-get? event-attendees { event-id: event-id, attendee: tx-sender })) err-already-exists)
    
    (map-set event-attendees
      { event-id: event-id, attendee: tx-sender }
      { registered-block: stacks-block-height, attended: false }
    )
    
    (map-set community-events event-id (merge event-data {
      attendee-count: (+ (get attendee-count event-data) u1)
    }))
    (ok true)
  )
)

(define-public (mark-attendance (event-id uint))
  (let
    (
      (attendee-data (unwrap! (map-get? event-attendees { event-id: event-id, attendee: tx-sender }) err-not-found))
    )
    (map-set event-attendees
      { event-id: event-id, attendee: tx-sender }
      (merge attendee-data { attended: true })
    )
    (ok true)
  )
)

(define-public (file-dispute (respondent principal) (description (string-ascii 500)))
  (let
    (
      (dispute-id (var-get next-dispute-id))
    )
    (map-set disputes dispute-id {
      complainant: tx-sender,
      respondent: respondent,
      description: description,
      status: "open",
      mediator: none,
      resolution: none,
      created-block: stacks-block-height,
      resolved-block: none
    })
    
    (var-set next-dispute-id (+ dispute-id u1))
    (ok dispute-id)
  )
)

(define-public (assign-mediator (dispute-id uint) (mediator principal))
  (let
    (
      (dispute-data (unwrap! (map-get? disputes dispute-id) err-not-found))
    )
    (asserts! (is-eq (get status dispute-data) "open") err-invalid-status)
    
    (map-set disputes dispute-id (merge dispute-data {
      mediator: (some mediator),
      status: "in-mediation"
    }))
    (ok true)
  )
)

(define-public (resolve-dispute (dispute-id uint) (resolution (string-ascii 500)))
  (let
    (
      (dispute-data (unwrap! (map-get? disputes dispute-id) err-not-found))
    )
    (asserts! (is-eq (some tx-sender) (get mediator dispute-data)) err-unauthorized)
    (asserts! (is-eq (get status dispute-data) "in-mediation") err-invalid-status)
    
    (map-set disputes dispute-id (merge dispute-data {
      status: "resolved",
      resolution: (some resolution),
      resolved-block: (some stacks-block-height)
    }))
    (ok true)
  )
)

(define-public (complete-onboarding (mentor (optional principal)))
  (begin
    (asserts! (is-none (map-get? onboarding-status tx-sender)) err-already-exists)
    
    (map-set onboarding-status tx-sender {
      orientation-completed: true,
      mentor: mentor,
      onboarded-block: stacks-block-height,
      training-modules: u0
    })
    
    (var-set total-members-onboarded (+ (var-get total-members-onboarded) u1))
    (ok true)
  )
)

(define-public (update-reputation (member principal) (rating uint) (service-type (string-ascii 20)))
  (let
    (
      (rep-data (default-to 
        { total-reviews: u0, average-rating: u0, services-provided: u0, services-received: u0, projects-participated: u0, disputes-resolved: u0 }
        (map-get? member-reputation member)
      ))
      (new-total-reviews (+ (get total-reviews rep-data) u1))
      (new-average (/ (+ (* (get average-rating rep-data) (get total-reviews rep-data)) rating) new-total-reviews))
    )
    (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-input)
    
    (map-set member-reputation member (merge rep-data {
      total-reviews: new-total-reviews,
      average-rating: new-average,
      services-provided: (if (is-eq service-type "provided") (+ (get services-provided rep-data) u1) (get services-provided rep-data)),
      services-received: (if (is-eq service-type "received") (+ (get services-received rep-data) u1) (get services-received rep-data))
    }))
    (ok true)
  )
)

(define-public (update-metric (metric-name (string-ascii 50)) (value uint))
  (begin
    (map-set community-metrics metric-name value)
    (ok true)
  )
)

;; title: community-coordinator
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

