;; RPA Bot Manager Contract
;; Manages bot deployment, task scheduling, and lifecycle operations

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-BOT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-INPUT (err u102))
(define-constant ERR-BOT-ALREADY-EXISTS (err u103))
(define-constant ERR-TASK-NOT-FOUND (err u104))

;; Data Variables
(define-data-var next-bot-id uint u1)
(define-data-var next-task-id uint u1)

;; Data Maps
(define-map bots
  { bot-id: uint }
  {
    name: (string-ascii 50),
    owner: principal,
    status: (string-ascii 20),
    created-at: uint,
    last-updated: uint,
    bot-type: (string-ascii 30),
    resource-requirements: uint
  }
)

(define-map tasks
  { task-id: uint }
  {
    bot-id: uint,
    name: (string-ascii 100),
    priority: uint,
    status: (string-ascii 20),
    scheduled-time: uint,
    estimated-duration: uint,
    created-by: principal
  }
)

(define-map bot-permissions
  { bot-id: uint, user: principal }
  { can-manage: bool, can-execute: bool }
)

;; Read-only functions
(define-read-only (get-bot (bot-id uint))
  (map-get? bots { bot-id: bot-id })
)

(define-read-only (get-task (task-id uint))
  (map-get? tasks { task-id: task-id })
)

(define-read-only (get-bot-permission (bot-id uint) (user principal))
  (default-to { can-manage: false, can-execute: false }
    (map-get? bot-permissions { bot-id: bot-id, user: user }))
)

(define-read-only (get-next-bot-id)
  (var-get next-bot-id)
)

(define-read-only (get-next-task-id)
  (var-get next-task-id)
)

;; Private functions
(define-private (is-bot-owner (bot-id uint) (user principal))
  (match (get-bot bot-id)
    bot-data (is-eq (get owner bot-data) user)
    false
  )
)

(define-private (has-bot-permission (bot-id uint) (user principal) (permission-type (string-ascii 10)))
  (let ((permissions (get-bot-permission bot-id user)))
    (if (is-eq permission-type "manage")
      (get can-manage permissions)
      (get can-execute permissions)
    )
  )
)

;; Public functions
(define-public (register-bot (name (string-ascii 50)) (bot-type (string-ascii 30)) (resource-requirements uint))
  (let ((bot-id (var-get next-bot-id)))
    (asserts! (> (len name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len bot-type) u0) ERR-INVALID-INPUT)
    (asserts! (<= resource-requirements u1000) ERR-INVALID-INPUT)

    (map-set bots
      { bot-id: bot-id }
      {
        name: name,
        owner: tx-sender,
        status: "inactive",
        created-at: block-height,
        last-updated: block-height,
        bot-type: bot-type,
        resource-requirements: resource-requirements
      }
    )

    (var-set next-bot-id (+ bot-id u1))
    (ok bot-id)
  )
)

(define-public (update-bot-status (bot-id uint) (new-status (string-ascii 20)))
  (let ((bot-data (unwrap! (get-bot bot-id) ERR-BOT-NOT-FOUND)))
    (asserts! (is-bot-owner bot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> (len new-status) u0) ERR-INVALID-INPUT)

    (map-set bots
      { bot-id: bot-id }
      (merge bot-data { status: new-status, last-updated: block-height })
    )
    (ok true)
  )
)

(define-public (schedule-task (bot-id uint) (task-name (string-ascii 100)) (priority uint) (scheduled-time uint) (estimated-duration uint))
  (let ((task-id (var-get next-task-id)))
    (asserts! (is-some (get-bot bot-id)) ERR-BOT-NOT-FOUND)
    (asserts! (or (is-bot-owner bot-id tx-sender) (has-bot-permission bot-id tx-sender "execute")) ERR-NOT-AUTHORIZED)
    (asserts! (> (len task-name) u0) ERR-INVALID-INPUT)
    (asserts! (<= priority u10) ERR-INVALID-INPUT)
    (asserts! (> estimated-duration u0) ERR-INVALID-INPUT)

    (map-set tasks
      { task-id: task-id }
      {
        bot-id: bot-id,
        name: task-name,
        priority: priority,
        status: "scheduled",
        scheduled-time: scheduled-time,
        estimated-duration: estimated-duration,
        created-by: tx-sender
      }
    )

    (var-set next-task-id (+ task-id u1))
    (ok task-id)
  )
)

(define-public (update-task-status (task-id uint) (new-status (string-ascii 20)))
  (let ((task-data (unwrap! (get-task task-id) ERR-TASK-NOT-FOUND)))
    (asserts! (or (is-eq (get created-by task-data) tx-sender)
                  (is-bot-owner (get bot-id task-data) tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (> (len new-status) u0) ERR-INVALID-INPUT)

    (map-set tasks
      { task-id: task-id }
      (merge task-data { status: new-status })
    )
    (ok true)
  )
)

(define-public (grant-bot-permission (bot-id uint) (user principal) (can-manage bool) (can-execute bool))
  (begin
    (asserts! (is-bot-owner bot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (get-bot bot-id)) ERR-BOT-NOT-FOUND)

    (map-set bot-permissions
      { bot-id: bot-id, user: user }
      { can-manage: can-manage, can-execute: can-execute }
    )
    (ok true)
  )
)

(define-public (revoke-bot-permission (bot-id uint) (user principal))
  (begin
    (asserts! (is-bot-owner bot-id tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (get-bot bot-id)) ERR-BOT-NOT-FOUND)

    (map-delete bot-permissions { bot-id: bot-id, user: user })
    (ok true)
  )
)
