;; title: SwapEscrow
;; version: 1.0.0
;; summary: Atomic token swap escrow for secure peer-to-peer exchanges
;; description: An on-chain escrow system for atomic tokenized currency swaps between users,
;;              ensuring simultaneous asset delivery with no counterparty risk.

;; traits
;; SIP-010 Fungible Token Standard
(define-trait sip-010-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-name () (response (string-ascii 32) uint))
    (get-symbol () (response (string-ascii 32) uint))
    (get-decimals () (response uint uint))
    (get-balance (principal) (response uint uint))
    (get-total-supply () (response uint uint))
    (get-token-uri () (response (optional (string-utf8 256)) uint))
  )
)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-expired (err u104))
(define-constant err-not-expired (err u105))
(define-constant err-already-completed (err u106))
(define-constant err-already-cancelled (err u107))
(define-constant err-transfer-failed (err u108))
(define-constant err-invalid-amount (err u109))
(define-constant err-invalid-counterparty (err u110))

;; data vars
(define-data-var next-swap-id uint u0)
(define-data-var contract-paused bool false)

;; data maps
(define-map swaps
  uint
  {
    initiator: principal,
    counterparty: principal,
    initiator-token: principal,
    counterparty-token: principal,
    initiator-amount: uint,
    counterparty-amount: uint,
    expiration-block: uint,
    status: (string-ascii 20),
    created-at: uint
  }
)

(define-map user-swap-count principal uint)

;; private functions

(define-private (increment-swap-id)
  (let ((current-id (var-get next-swap-id)))
    (var-set next-swap-id (+ current-id u1))
    current-id
  )
)

(define-private (increment-user-swaps (user principal))
  (let ((current-count (default-to u0 (map-get? user-swap-count user))))
    (map-set user-swap-count user (+ current-count u1))
    (ok true)
  )
)

;; read only functions

(define-read-only (get-swap (swap-id uint))
  (ok (map-get? swaps swap-id))
)

(define-read-only (get-user-swap-count (user principal))
  (ok (default-to u0 (map-get? user-swap-count user)))
)

(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

(define-read-only (get-next-swap-id)
  (ok (var-get next-swap-id))
)

(define-read-only (is-swap-expired (swap-id uint) (current-height uint))
  (match (map-get? swaps swap-id)
    swap (ok (>= current-height (get expiration-block swap)))
    (err err-not-found)
  )
)

(define-read-only (can-execute-swap (swap-id uint) (current-height uint))
  (match (map-get? swaps swap-id)
    swap (ok (and
      (is-eq (get status swap) "pending")
      (< current-height (get expiration-block swap))
    ))
    (err err-not-found)
  )
)

;; public functions

;; Create a new swap escrow
(define-public (create-swap
    (counterparty principal)
    (initiator-token <sip-010-trait>)
    (counterparty-token <sip-010-trait>)
    (initiator-amount uint)
    (counterparty-amount uint)
    (expiration-blocks uint)
  )
  (let
    (
      (swap-id (increment-swap-id))
      (expiration-block (+ stacks-block-height expiration-blocks))
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) err-owner-only)
    (asserts! (> initiator-amount u0) err-invalid-amount)
    (asserts! (> counterparty-amount u0) err-invalid-amount)
    (asserts! (not (is-eq tx-sender counterparty)) err-invalid-counterparty)
    (asserts! (> expiration-blocks u0) err-invalid-amount)

    ;; Transfer initiator's tokens to escrow
    (try! (contract-call? initiator-token transfer
      initiator-amount
      tx-sender
      (as-contract tx-sender)
      none
    ))

    ;; Store swap details
    (map-set swaps swap-id {
      initiator: tx-sender,
      counterparty: counterparty,
      initiator-token: (contract-of initiator-token),
      counterparty-token: (contract-of counterparty-token),
      initiator-amount: initiator-amount,
      counterparty-amount: counterparty-amount,
      expiration-block: expiration-block,
      status: "pending",
      created-at: stacks-block-height
    })

    ;; Update user swap count
    (unwrap-panic (increment-user-swaps tx-sender))

    (ok swap-id)
  )
)

;; Execute the swap - called by counterparty to complete the atomic swap
(define-public (execute-swap
    (swap-id uint)
    (counterparty-token <sip-010-trait>)
    (initiator-token <sip-010-trait>)
  )
  (let
    (
      (swap (unwrap! (map-get? swaps swap-id) err-not-found))
    )
    ;; Validations
    (asserts! (not (var-get contract-paused)) err-owner-only)
    (asserts! (is-eq tx-sender (get counterparty swap)) err-unauthorized)
    (asserts! (is-eq (get status swap) "pending") err-already-completed)
    (asserts! (< stacks-block-height (get expiration-block swap)) err-expired)
    (asserts! (is-eq (contract-of counterparty-token) (get counterparty-token swap)) err-unauthorized)
    (asserts! (is-eq (contract-of initiator-token) (get initiator-token swap)) err-unauthorized)

    ;; Transfer counterparty's tokens to initiator
    (try! (contract-call? counterparty-token transfer
      (get counterparty-amount swap)
      tx-sender
      (get initiator swap)
      none
    ))

    ;; Transfer initiator's tokens from escrow to counterparty
    (try! (as-contract (contract-call? initiator-token transfer
      (get initiator-amount swap)
      tx-sender
      (get counterparty swap)
      none
    )))

    ;; Update swap status
    (map-set swaps swap-id (merge swap { status: "completed" }))

    ;; Update user swap count
    (unwrap-panic (increment-user-swaps tx-sender))

    (ok true)
  )
)

;; Cancel swap and refund initiator (only if expired or by initiator before execution)
(define-public (cancel-swap
    (swap-id uint)
    (initiator-token <sip-010-trait>)
  )
  (let
    (
      (swap (unwrap! (map-get? swaps swap-id) err-not-found))
      (is-expired (>= stacks-block-height (get expiration-block swap)))
    )
    ;; Validations
    (asserts! (is-eq tx-sender (get initiator swap)) err-unauthorized)
    (asserts! (is-eq (get status swap) "pending") err-already-completed)
    (asserts! (is-eq (contract-of initiator-token) (get initiator-token swap)) err-unauthorized)
    (asserts! is-expired err-not-expired)

    ;; Refund initiator's tokens from escrow
    (try! (as-contract (contract-call? initiator-token transfer
      (get initiator-amount swap)
      tx-sender
      (get initiator swap)
      none
    )))

    ;; Update swap status
    (map-set swaps swap-id (merge swap { status: "cancelled" }))

    (ok true)
  )
)

;; Admin function to pause contract
(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Admin function to unpause contract
(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused false)
    (ok true)
  )
)
