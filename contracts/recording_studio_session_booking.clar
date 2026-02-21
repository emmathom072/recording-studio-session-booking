;; title: recording_studio_session_booking
;; version: 1.0.0
;; summary: Smart contract for Recording Studio Session Booking

;; Error codes
(define-constant ERR-NOT-FOUND (err u100))
(define-constant ERR-UNAUTHORIZED (err u101))
(define-constant ERR-SESSION-BOOKED (err u102))
(define-constant ERR-INVALID-TIME (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-ALREADY-EXISTS (err u105))

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant SESSION-DURATION u3600)
(define-constant HOURLY-RATE u100000000)

;; Data structures
(define-map sessions
  { session-id: uint }
  {
    artist: principal,
    studio-room: (string-ascii 64),
    start-time: uint,
    end-time: uint,
    price: uint,
    status: (string-ascii 16),
    notes: (string-ascii 256),
    booking-height: uint
  }
)

(define-map studio-rooms
  { room-name: (string-ascii 64) }
  {
    hourly-rate: uint,
    capacity: uint,
    equipment: (string-ascii 256),
    available: bool,
    created-at: uint
  }
)

(define-map session-payments
  { session-id: uint }
  {
    artist: principal,
    amount-paid: uint,
    payment-date: uint,
    payment-status: (string-ascii 16)
  }
)

(define-map artist-preferences
  { artist: principal }
  {
    preferred-room: (string-ascii 64),
    total-sessions: uint,
    total-spent: uint,
    last-session-date: uint
  }
)

;; State variables
(define-data-var session-counter uint u0)
(define-data-var contract-balance uint u0)

;; Initialize studio room
(define-public (add-studio-room (room-name (string-ascii 64)) (hourly-rate uint) (capacity uint) (equipment (string-ascii 256)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    (asserts! (is-none (map-get? studio-rooms { room-name: room-name })) ERR-ALREADY-EXISTS)
    (ok (map-set studio-rooms
      { room-name: room-name }
      {
        hourly-rate: hourly-rate,
        capacity: capacity,
        equipment: equipment,
        available: true,
        created-at: burn-block-height
      }
    ))
  )
)

;; Book a studio session
(define-public (book-session (session-id uint) (room-name (string-ascii 64)) (start-time uint) (duration uint))
  (let
    (
      (room (map-get? studio-rooms { room-name: room-name }))
      (session-price (if (is-some room) (* (get hourly-rate (unwrap! room ERR-NOT-FOUND)) duration) u0))
    )
    (begin
      (asserts! (is-some room) ERR-NOT-FOUND)
      (asserts! (get available (unwrap! room ERR-NOT-FOUND)) ERR-SESSION-BOOKED)
      (asserts! (> duration u0) ERR-INVALID-TIME)
      (asserts! (is-none (map-get? sessions { session-id: session-id })) ERR-ALREADY-EXISTS)
      (asserts! (>= (stx-get-balance tx-sender) session-price) ERR-INSUFFICIENT-BALANCE)
      (try! (stx-transfer? session-price tx-sender (as-contract tx-sender)))
      (map-set sessions
        { session-id: session-id }
        {
          artist: tx-sender,
          studio-room: room-name,
          start-time: start-time,
          end-time: (+ start-time (* duration u3600)),
          price: session-price,
          status: "confirmed",
          notes: "",
          booking-height: burn-block-height
        }
      )
      (var-set contract-balance (+ (var-get contract-balance) session-price))
      (var-set session-counter (+ (var-get session-counter) u1))
      (ok session-id)
    )
  )
)

;; Cancel a booking
(define-public (cancel-session (session-id uint))
  (let
    (
      (session (map-get? sessions { session-id: session-id }))
    )
    (begin
      (asserts! (is-some session) ERR-NOT-FOUND)
      (let ((session-data (unwrap! session ERR-NOT-FOUND)))
        (begin
          (asserts! (is-eq (get artist session-data) tx-sender) ERR-UNAUTHORIZED)
          (asserts! (not (is-eq (get status session-data) "cancelled")) ERR-INVALID-TIME)
          (try! (stx-transfer? (get price session-data) (as-contract tx-sender) tx-sender))
          (map-set sessions
            { session-id: session-id }
            (merge session-data { status: "cancelled" })
          )
          (var-set contract-balance (- (var-get contract-balance) (get price session-data)))
          (ok true)
        )
      )
    )
  )
)

;; Record payment for session
(define-public (record-payment (session-id uint) (amount uint))
  (let
    (
      (session (map-get? sessions { session-id: session-id }))
    )
    (begin
      (asserts! (is-some session) ERR-NOT-FOUND)
      (let ((session-data (unwrap! session ERR-NOT-FOUND)))
        (begin
          (asserts! (is-eq (get artist session-data) tx-sender) ERR-UNAUTHORIZED)
          (map-set session-payments
            { session-id: session-id }
            {
              artist: tx-sender,
              amount-paid: amount,
              payment-date: burn-block-height,
              payment-status: "paid"
            }
          )
          (ok true)
        )
      )
    )
  )
)

;; Get session details
(define-read-only (get-session-details (session-id uint))
  (map-get? sessions { session-id: session-id })
)

;; Get studio room information
(define-read-only (get-studio-room (room-name (string-ascii 64)))
  (map-get? studio-rooms { room-name: room-name })
)

;; Get artist booking history
(define-read-only (get-artist-stats (artist principal))
  (map-get? artist-preferences { artist: artist })
)

;; Get total sessions booked
(define-read-only (get-total-sessions)
  (var-get session-counter)
)

;; Get contract balance
(define-read-only (get-contract-balance)
  (var-get contract-balance)
)

;; Get session payment status
(define-read-only (get-session-payment (session-id uint))
  (map-get? session-payments { session-id: session-id })
)
