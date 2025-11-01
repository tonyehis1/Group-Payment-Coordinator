;; Group Payment Coordinator Smart Contract
;; A contract for coordinating group payments with participant tracking

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-already-paid (err u103))
(define-constant err-not-participant (err u104))
(define-constant err-payment-closed (err u105))
(define-constant err-payment-not-closed (err u106))
(define-constant err-insufficient-amount (err u107))
(define-constant err-invalid-split (err u108))
(define-constant err-unauthorized (err u109))

;; Data Variables
(define-data-var payment-nonce uint u0)

;; Data Maps
(define-map payments
    { payment-id: uint }
    {
        organizer: principal,
        title: (string-ascii 100),
        total-amount: uint,
        amount-collected: uint,
        participant-count: uint,
        deadline: uint,
        is-closed: bool,
        created-at: uint
    }
)

(define-map participants
    { payment-id: uint, participant: principal }
    {
        share-amount: uint,
        has-paid: bool,
        paid-amount: uint,
        paid-at: uint
    }
)

(define-map payment-participants
    { payment-id: uint, index: uint }
    principal
)

;; Private Functions
(define-private (get-current-time)
    (default-to u0 (get-stacks-block-info? time u0))
)

;; Read-only Functions
(define-read-only (get-payment (payment-id uint))
    (ok (map-get? payments { payment-id: payment-id }))
)

(define-read-only (get-participant-info (payment-id uint) (participant principal))
    (ok (map-get? participants { payment-id: payment-id, participant: participant }))
)

(define-read-only (get-payment-nonce)
    (ok (var-get payment-nonce))
)

(define-read-only (is-participant (payment-id uint) (participant principal))
    (ok (is-some (map-get? participants { payment-id: payment-id, participant: participant })))
)

(define-read-only (has-user-paid (payment-id uint) (participant principal))
    (match (map-get? participants { payment-id: payment-id, participant: participant })
        participant-data (ok (get has-paid participant-data))
        (ok false)
    )
)

(define-read-only (get-payment-progress (payment-id uint))
    (match (map-get? payments { payment-id: payment-id })
        payment-data 
        (ok {
            total-amount: (get total-amount payment-data),
            amount-collected: (get amount-collected payment-data),
            participant-count: (get participant-count payment-data),
            is-closed: (get is-closed payment-data),
            progress-percentage: (if (> (get total-amount payment-data) u0)
                (/ (* (get amount-collected payment-data) u100) (get total-amount payment-data))
                u0
            )
        })
        (err err-not-found)
    )
)

;; Public Functions

;; Create a new group payment
(define-public (create-payment 
    (title (string-ascii 100))
    (total-amount uint)
    (deadline uint))
    (let
        (
            (payment-id (+ (var-get payment-nonce) u1))
            (current-time (get-current-time))
        )
        (asserts! (> total-amount u0) err-insufficient-amount)
        (asserts! (> deadline current-time) err-invalid-split)
        
        (map-set payments
            { payment-id: payment-id }
            {
                organizer: tx-sender,
                title: title,
                total-amount: total-amount,
                amount-collected: u0,
                participant-count: u0,
                deadline: deadline,
                is-closed: false,
                created-at: current-time
            }
        )
        (var-set payment-nonce payment-id)
        (ok payment-id)
    )
)

;; Add a participant to a payment
(define-public (add-participant 
    (payment-id uint)
    (participant principal)
    (share-amount uint))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get organizer payment-data)) err-unauthorized)
        (asserts! (not (get is-closed payment-data)) err-payment-closed)
        (asserts! (is-none (map-get? participants { payment-id: payment-id, participant: participant })) err-already-exists)
        (asserts! (> share-amount u0) err-insufficient-amount)
        
        (map-set participants
            { payment-id: payment-id, participant: participant }
            {
                share-amount: share-amount,
                has-paid: false,
                paid-amount: u0,
                paid-at: u0
            }
        )
        
        (map-set payment-participants
            { payment-id: payment-id, index: (get participant-count payment-data) }
            participant
        )
        
        (map-set payments
            { payment-id: payment-id }
            (merge payment-data { participant-count: (+ (get participant-count payment-data) u1) })
        )
        (ok true)
    )
)

;; Make a payment
(define-public (make-payment (payment-id uint) (amount uint))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
            (participant-data (unwrap! (map-get? participants { payment-id: payment-id, participant: tx-sender }) err-not-participant))
            (current-time (get-current-time))
        )
        (asserts! (not (get is-closed payment-data)) err-payment-closed)
        (asserts! (not (get has-paid participant-data)) err-already-paid)
        (asserts! (>= amount (get share-amount participant-data)) err-insufficient-amount)
        
        ;; Transfer STX from participant to organizer
        (try! (stx-transfer? amount tx-sender (get organizer payment-data)))
        
        ;; Update participant data
        (map-set participants
            { payment-id: payment-id, participant: tx-sender }
            (merge participant-data {
                has-paid: true,
                paid-amount: amount,
                paid-at: current-time
            })
        )
        
        ;; Update payment data
        (map-set payments
            { payment-id: payment-id }
            (merge payment-data {
                amount-collected: (+ (get amount-collected payment-data) amount)
            })
        )
        (ok true)
    )
)

;; Close a payment (organizer only)
(define-public (close-payment (payment-id uint))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get organizer payment-data)) err-unauthorized)
        (asserts! (not (get is-closed payment-data)) err-payment-closed)
        
        (map-set payments
            { payment-id: payment-id }
            (merge payment-data { is-closed: true })
        )
        (ok true)
    )
)

;; Reopen a payment (organizer only)
(define-public (reopen-payment (payment-id uint))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
        )
        (asserts! (is-eq tx-sender (get organizer payment-data)) err-unauthorized)
        (asserts! (get is-closed payment-data) err-payment-not-closed)
        
        (map-set payments
            { payment-id: payment-id }
            (merge payment-data { is-closed: false })
        )
        (ok true)
    )
)

;; Update participant share amount (organizer only, before participant pays)
(define-public (update-participant-share
    (payment-id uint)
    (participant principal)
    (new-share-amount uint))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
            (participant-data (unwrap! (map-get? participants { payment-id: payment-id, participant: participant }) err-not-participant))
        )
        (asserts! (is-eq tx-sender (get organizer payment-data)) err-unauthorized)
        (asserts! (not (get has-paid participant-data)) err-already-paid)
        (asserts! (> new-share-amount u0) err-insufficient-amount)
        
        (map-set participants
            { payment-id: payment-id, participant: participant }
            (merge participant-data { share-amount: new-share-amount })
        )
        (ok true)
    )
)

;; Remove participant (organizer only, before participant pays)
(define-public (remove-participant
    (payment-id uint)
    (participant principal))
    (let
        (
            (payment-data (unwrap! (map-get? payments { payment-id: payment-id }) err-not-found))
            (participant-data (unwrap! (map-get? participants { payment-id: payment-id, participant: participant }) err-not-participant))
        )
        (asserts! (is-eq tx-sender (get organizer payment-data)) err-unauthorized)
        (asserts! (not (get has-paid participant-data)) err-already-paid)
        
        (map-delete participants { payment-id: payment-id, participant: participant })
        (ok true)
    )
)