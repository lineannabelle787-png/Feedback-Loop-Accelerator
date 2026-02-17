;; Micro-Win-Detector Smart Contract
;; Highlights small improvements in real-time

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-input (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-invalid-category (err u105))

;; Maximum values for validation
(define-constant max-description-length u500)
(define-constant max-category-length u50)
(define-constant max-wins-per-query u100)

;; Data Variables
(define-data-var total-wins-recorded uint u0)
(define-data-var contract-paused bool false)

;; Data Maps

;; Stores individual win records
(define-map wins
  { win-id: uint }
  {
    user: principal,
    description: (string-utf8 500),
    category: (string-utf8 50),
    value: uint,
    timestamp: uint,
    block-height: uint,
    verified: bool
  }
)

;; Tracks total wins per user
(define-map user-win-counts
  { user: principal }
  { count: uint, last-win-timestamp: uint }
)

;; Tracks wins by category
(define-map category-stats
  { category: (string-utf8 50) }
  { total-wins: uint, total-value: uint }
)

;; Maps user to their win IDs for easy retrieval
(define-map user-win-ids
  { user: principal, index: uint }
  { win-id: uint }
)

;; Tracks active streaks for users
(define-map user-streaks
  { user: principal }
  { current-streak: uint, longest-streak: uint, last-activity-day: uint }
)

;; Read-only functions

;; Get total number of wins recorded
(define-read-only (get-total-wins)
  (ok (var-get total-wins-recorded))
)

;; Check if contract is paused
(define-read-only (is-paused)
  (ok (var-get contract-paused))
)

;; Get win details by ID
(define-read-only (get-win-details (win-id uint))
  (ok (map-get? wins { win-id: win-id }))
)

;; Get user's total win count
(define-read-only (get-user-win-count (user principal))
  (ok (default-to
    { count: u0, last-win-timestamp: u0 }
    (map-get? user-win-counts { user: user })
  ))
)

;; Get category statistics
(define-read-only (get-category-stats (category (string-utf8 50)))
  (ok (default-to
    { total-wins: u0, total-value: u0 }
    (map-get? category-stats { category: category })
  ))
)

;; Get user's streak information
(define-read-only (get-user-streak (user principal))
  (ok (default-to
    { current-streak: u0, longest-streak: u0, last-activity-day: u0 }
    (map-get? user-streaks { user: user })
  ))
)

;; Get specific win ID for a user by index
(define-read-only (get-user-win-id (user principal) (index uint))
  (ok (map-get? user-win-ids { user: user, index: index }))
)

;; Calculate user's total value across all wins
(define-read-only (get-user-total-value (user principal))
  (let
    (
      (user-data (default-to
        { count: u0, last-win-timestamp: u0 }
        (map-get? user-win-counts { user: user })
      ))
    )
    (ok (get count user-data))
  )
)

;; Check if user has recorded any wins
(define-read-only (has-wins (user principal))
  (let
    (
      (user-data (map-get? user-win-counts { user: user }))
    )
    (ok (is-some user-data))
  )
)

;; Private functions

;; Update category statistics
(define-private (update-category-stats (category (string-utf8 50)) (value uint))
  (let
    (
      (current-stats (default-to
        { total-wins: u0, total-value: u0 }
        (map-get? category-stats { category: category })
      ))
    )
    (map-set category-stats
      { category: category }
      {
        total-wins: (+ (get total-wins current-stats) u1),
        total-value: (+ (get total-value current-stats) value)
      }
    )
  )
)

;; Update user streak
(define-private (update-user-streak (user principal) (current-day uint))
  (let
    (
      (streak-data (default-to
        { current-streak: u0, longest-streak: u0, last-activity-day: u0 }
        (map-get? user-streaks { user: user })
      ))
      (last-day (get last-activity-day streak-data))
      (current-streak-val (get current-streak streak-data))
      (new-streak (if (is-eq (+ last-day u1) current-day)
        (+ current-streak-val u1)
        u1
      ))
      (longest-streak-val (get longest-streak streak-data))
      (new-longest (if (> new-streak longest-streak-val) new-streak longest-streak-val))
    )
    (map-set user-streaks
      { user: user }
      {
        current-streak: new-streak,
        longest-streak: new-longest,
        last-activity-day: current-day
      }
    )
  )
)

;; Public functions

;; Record a new micro-win
(define-public (record-win (description (string-utf8 500)) (category (string-utf8 50)) (value uint))
  (let
    (
      (user tx-sender)
      (new-win-id (var-get total-wins-recorded))
      (current-time stacks-block-height)
      (current-block stacks-block-height)
      (current-day (/ current-time u86400))
      (user-data (default-to
        { count: u0, last-win-timestamp: u0 }
        (map-get? user-win-counts { user: user })
      ))
      (user-count (get count user-data))
    )
    ;; Validation
    (asserts! (not (var-get contract-paused)) err-unauthorized)
    (asserts! (> (len description) u0) err-invalid-input)
    (asserts! (> (len category) u0) err-invalid-input)
    (asserts! (> value u0) err-invalid-input)
    
    ;; Store the win
    (map-set wins
      { win-id: new-win-id }
      {
        user: user,
        description: description,
        category: category,
        value: value,
        timestamp: current-time,
        block-height: current-block,
        verified: true
      }
    )
    
    ;; Update user win count
    (map-set user-win-counts
      { user: user }
      { count: (+ user-count u1), last-win-timestamp: current-time }
    )
    
    ;; Store win ID for user
    (map-set user-win-ids
      { user: user, index: user-count }
      { win-id: new-win-id }
    )
    
    ;; Update category stats
    (update-category-stats category value)
    
    ;; Update user streak
    (update-user-streak user current-day)
    
    ;; Increment total wins
    (var-set total-wins-recorded (+ new-win-id u1))
    
    (ok new-win-id)
  )
)

;; Toggle contract pause state (owner only)
(define-public (toggle-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Verify a win (owner only)
(define-public (verify-win (win-id uint))
  (let
    (
      (win-data (unwrap! (map-get? wins { win-id: win-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set wins
      { win-id: win-id }
      (merge win-data { verified: true })
    )
    (ok true)
  )
)

;; title: micro-win-detector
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

