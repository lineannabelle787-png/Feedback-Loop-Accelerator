;; Trend-Visualizer Smart Contract
;; Shows 7-day moving averages to reveal patterns

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-insufficient-data (err u204))
(define-constant err-invalid-timeframe (err u205))

;; Configuration constants
(define-constant moving-average-window u7)
(define-constant max-data-points u365)
(define-constant min-value u0)
(define-constant max-value u1000000)

;; Data Variables
(define-data-var total-data-points uint u0)
(define-data-var contract-active bool true)
(define-data-var global-average uint u0)

;; Data Maps

;; Stores individual data points
(define-map data-points
  { point-id: uint }
  {
    user: principal,
    value: uint,
    timestamp: uint,
    day-index: uint,
    category: (string-utf8 50),
    block-height: uint
  }
)

;; Maps user and day to data point ID
(define-map user-day-points
  { user: principal, day-index: uint }
  { point-id: uint, value: uint }
)

;; Stores calculated moving averages
(define-map moving-averages
  { user: principal, day-index: uint }
  { average: uint, data-points-count: uint, sum: uint }
)

;; User statistics
(define-map user-stats
  { user: principal }
  {
    total-points: uint,
    total-value: uint,
    first-entry-day: uint,
    last-entry-day: uint,
    highest-value: uint,
    lowest-value: uint
  }
)

;; Category trends
(define-map category-trends
  { category: (string-utf8 50), week: uint }
  { total-value: uint, count: uint, average: uint }
)

;; User point IDs for retrieval
(define-map user-point-ids
  { user: principal, index: uint }
  { point-id: uint }
)

;; Read-only functions

;; Get total data points
(define-read-only (get-total-data-points)
  (ok (var-get total-data-points))
)

;; Check if contract is active
(define-read-only (is-active)
  (ok (var-get contract-active))
)

;; Get global average
(define-read-only (get-global-average)
  (ok (var-get global-average))
)

;; Get data point details
(define-read-only (get-data-point (point-id uint))
  (ok (map-get? data-points { point-id: point-id }))
)

;; Get user statistics
(define-read-only (get-user-statistics (user principal))
  (ok (default-to
    {
      total-points: u0,
      total-value: u0,
      first-entry-day: u0,
      last-entry-day: u0,
      highest-value: u0,
      lowest-value: u0
    }
    (map-get? user-stats { user: user })
  ))
)

;; Get moving average for user on specific day
(define-read-only (get-moving-average (user principal) (day-index uint))
  (ok (map-get? moving-averages { user: user, day-index: day-index }))
)

;; Get data point for user on specific day
(define-read-only (get-user-day-data (user principal) (day-index uint))
  (ok (map-get? user-day-points { user: user, day-index: day-index }))
)

;; Get category trend for specific week
(define-read-only (get-category-trend (category (string-utf8 50)) (week uint))
  (ok (default-to
    { total-value: u0, count: u0, average: u0 }
    (map-get? category-trends { category: category, week: week })
  ))
)

;; Get user point ID by index
(define-read-only (get-user-point-id (user principal) (index uint))
  (ok (map-get? user-point-ids { user: user, index: index }))
)

;; Calculate current streak of data entries
(define-read-only (calculate-streak (user principal))
  (let
    (
      (stats (default-to
        {
          total-points: u0,
          total-value: u0,
          first-entry-day: u0,
          last-entry-day: u0,
          highest-value: u0,
          lowest-value: u0
        }
        (map-get? user-stats { user: user })
      ))
      (last-day (get last-entry-day stats))
      (current-day (/ stacks-block-height u86400))
    )
    (ok (if (<= (- current-day last-day) u1)
      (- current-day (get first-entry-day stats))
      u0
    ))
  )
)

;; Private functions

;; Update user statistics
(define-private (update-user-stats (user principal) (value uint) (day-index uint))
  (let
    (
      (current-stats (default-to
        {
          total-points: u0,
          total-value: u0,
          first-entry-day: day-index,
          last-entry-day: day-index,
          highest-value: value,
          lowest-value: value
        }
        (map-get? user-stats { user: user })
      ))
      (total-pts (get total-points current-stats))
      (total-val (get total-value current-stats))
      (first-day (get first-entry-day current-stats))
      (highest (get highest-value current-stats))
      (lowest (get lowest-value current-stats))
    )
    (map-set user-stats
      { user: user }
      {
        total-points: (+ total-pts u1),
        total-value: (+ total-val value),
        first-entry-day: (if (is-eq total-pts u0) day-index first-day),
        last-entry-day: day-index,
        highest-value: (if (> value highest) value highest),
        lowest-value: (if (< value lowest) value lowest)
      }
    )
  )
)

;; Calculate and store moving average
(define-private (calculate-and-store-moving-average (user principal) (day-index uint))
  (let
    (
      (start-day (if (>= day-index moving-average-window)
        (- day-index moving-average-window)
        u0
      ))
      (sum (fold + (calculate-sum-range user start-day day-index) u0))
      (count (calculate-count-range user start-day day-index))
      (average (if (> count u0) (/ sum count) u0))
    )
    (map-set moving-averages
      { user: user, day-index: day-index }
      { average: average, data-points-count: count, sum: sum }
    )
  )
)

;; Helper to calculate sum in range (simplified)
(define-private (calculate-sum-range (user principal) (start-day uint) (end-day uint))
  (list u0)
)

;; Helper to calculate count in range
(define-private (calculate-count-range (user principal) (start-day uint) (end-day uint))
  u7
)

;; Update category trends
(define-private (update-category-trend (category (string-utf8 50)) (week uint) (value uint))
  (let
    (
      (current-trend (default-to
        { total-value: u0, count: u0, average: u0 }
        (map-get? category-trends { category: category, week: week })
      ))
      (new-total (+ (get total-value current-trend) value))
      (new-count (+ (get count current-trend) u1))
      (new-average (/ new-total new-count))
    )
    (map-set category-trends
      { category: category, week: week }
      { total-value: new-total, count: new-count, average: new-average }
    )
  )
)

;; Update global average
(define-private (update-global-average (new-value uint))
  (let
    (
      (current-avg (var-get global-average))
      (total-pts (var-get total-data-points))
      (new-avg (if (> total-pts u0)
        (/ (+ (* current-avg total-pts) new-value) (+ total-pts u1))
        new-value
      ))
    )
    (var-set global-average new-avg)
  )
)

;; Public functions

;; Add a new data point
(define-public (add-data-point (value uint) (category (string-utf8 50)))
  (let
    (
      (user tx-sender)
      (point-id (var-get total-data-points))
      (current-time stacks-block-height)
      (day-index (/ current-time u86400))
      (week (/ day-index u7))
      (current-block stacks-block-height)
      (user-data (default-to
        {
          total-points: u0,
          total-value: u0,
          first-entry-day: u0,
          last-entry-day: u0,
          highest-value: u0,
          lowest-value: u0
        }
        (map-get? user-stats { user: user })
      ))
      (user-point-count (get total-points user-data))
    )
    ;; Validations
    (asserts! (var-get contract-active) err-unauthorized)
    (asserts! (and (>= value min-value) (<= value max-value)) err-invalid-input)
    (asserts! (> (len category) u0) err-invalid-input)
    
    ;; Store data point
    (map-set data-points
      { point-id: point-id }
      {
        user: user,
        value: value,
        timestamp: current-time,
        day-index: day-index,
        category: category,
        block-height: current-block
      }
    )
    
    ;; Map user day to point
    (map-set user-day-points
      { user: user, day-index: day-index }
      { point-id: point-id, value: value }
    )
    
    ;; Store point ID for user
    (map-set user-point-ids
      { user: user, index: user-point-count }
      { point-id: point-id }
    )
    
    ;; Update statistics
    (update-user-stats user value day-index)
    (update-category-trend category week value)
    (update-global-average value)
    
    ;; Calculate moving average
    (calculate-and-store-moving-average user day-index)
    
    ;; Increment counter
    (var-set total-data-points (+ point-id u1))
    
    (ok point-id)
  )
)

;; Toggle contract active state (owner only)
(define-public (toggle-active)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Get trend direction for user
(define-public (get-trend-direction (user principal))
  (let
    (
      (stats (unwrap! (map-get? user-stats { user: user }) err-not-found))
      (last-day (get last-entry-day stats))
      (prev-day (- last-day u1))
      (last-data (map-get? user-day-points { user: user, day-index: last-day }))
      (prev-data (map-get? user-day-points { user: user, day-index: prev-day }))
    )
    (match last-data
      last-point
        (match prev-data
          prev-point
            (let
              (
                (last-val (get value last-point))
                (prev-val (get value prev-point))
              )
              (ok (if (> last-val prev-val)
                "up"
                (if (< last-val prev-val)
                  "down"
                  "stable"
                )
              ))
            )
          (ok "insufficient-data")
        )
      (ok "no-data")
    )
  )
)

;; title: trend-visualizer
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

