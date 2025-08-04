;; Demand Response Program Contract
;; Automatically adjusts energy usage during peak demand periods

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-INVALID-CUSTOMER (err u401))
(define-constant ERR-INVALID-EVENT (err u402))
(define-constant ERR-EVENT-NOT-FOUND (err u403))
(define-constant ERR-ALREADY-ENROLLED (err u404))
(define-constant ERR-NOT-ENROLLED (err u405))
(define-constant ERR-EVENT-ENDED (err u406))

;; Data Variables
(define-data-var total-events uint u0)
(define-data-var total-participants uint u0)
(define-data-var current-event-id uint u0)

;; Compensation rates (micro-STX per kWh reduced)
(define-data-var peak-reduction-rate uint u200) ;; 0.0002 STX per kWh reduced during peak
(define-data-var emergency-reduction-rate uint u500) ;; 0.0005 STX per kWh reduced during emergency

;; Data Maps
(define-map demand-response-events
  { event-id: uint }
  {
    event-type: (string-ascii 20), ;; "peak", "emergency", "scheduled"
    start-time: uint,
    end-time: uint,
    target-reduction: uint, ;; percentage reduction target
    compensation-rate: uint,
    status: (string-ascii 10), ;; "active", "ended", "cancelled"
    total-participants: uint,
    total-reduction-achieved: uint
  }
)

(define-map customer-enrollments
  { customer-id: uint }
  {
    enrolled: bool,
    enrollment-date: uint,
    device-types: (list 5 (string-ascii 20)), ;; HVAC, water-heater, etc.
    max-reduction-capacity: uint, ;; kWh
    participation-history: uint, ;; number of events participated
    total-compensation: uint
  }
)

(define-map event-participations
  { customer-id: uint, event-id: uint }
  {
    baseline-usage: uint,
    actual-usage: uint,
    reduction-achieved: uint,
    compensation-earned: uint,
    participation-confirmed: bool,
    devices-adjusted: (list 5 (string-ascii 20))
  }
)

(define-map device-controls
  { customer-id: uint, device-type: (string-ascii 20) }
  {
    device-id: (string-ascii 50),
    controllable: bool,
    max-adjustment: uint, ;; percentage
    current-status: (string-ascii 10),
    last-adjustment: uint
  }
)

(define-map grid-conditions
  { timestamp: uint }
  {
    total-demand: uint,
    available-capacity: uint,
    reserve-margin: uint, ;; percentage
    alert-level: (string-ascii 10) ;; "normal", "watch", "warning", "emergency"
  }
)

;; Public Functions

;; Enroll customer in demand response program
(define-public (enroll-customer (customer-id uint) (device-types (list 5 (string-ascii 20))) (max-reduction-capacity uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> customer-id u0) ERR-INVALID-CUSTOMER)
    (asserts! (is-none (map-get? customer-enrollments { customer-id: customer-id })) ERR-ALREADY-ENROLLED)

    (map-set customer-enrollments
      { customer-id: customer-id }
      {
        enrolled: true,
        enrollment-date: block-height,
        device-types: device-types,
        max-reduction-capacity: max-reduction-capacity,
        participation-history: u0,
        total-compensation: u0
      }
    )

    (var-set total-participants (+ (var-get total-participants) u1))
    (ok customer-id)
  )
)

;; Create a demand response event
(define-public (create-demand-response-event (event-type (string-ascii 20)) (start-time uint) (end-time uint)
                                            (target-reduction uint) (compensation-rate uint))
  (let ((event-id (+ (var-get total-events) u1)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (< start-time end-time) ERR-INVALID-EVENT)
    (asserts! (<= target-reduction u50) ERR-INVALID-EVENT) ;; Max 50% reduction

    (map-set demand-response-events
      { event-id: event-id }
      {
        event-type: event-type,
        start-time: start-time,
        end-time: end-time,
        target-reduction: target-reduction,
        compensation-rate: compensation-rate,
        status: "active",
        total-participants: u0,
        total-reduction-achieved: u0
      }
    )

    (var-set total-events event-id)
    (var-set current-event-id event-id)
    (ok event-id)
  )
)

;; Record customer participation in event
(define-public (record-participation (customer-id uint) (event-id uint) (baseline-usage uint)
                                    (actual-usage uint) (devices-adjusted (list 5 (string-ascii 20))))
  (let (
    (enrollment (unwrap! (map-get? customer-enrollments { customer-id: customer-id }) ERR-NOT-ENROLLED))
    (event-info (unwrap! (map-get? demand-response-events { event-id: event-id }) ERR-EVENT-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get enrolled enrollment) ERR-NOT-ENROLLED)
    (asserts! (is-eq (get status event-info) "active") ERR-EVENT-ENDED)

    (let (
      (reduction-achieved (if (< actual-usage baseline-usage) (- baseline-usage actual-usage) u0))
      (compensation-earned (* reduction-achieved (get compensation-rate event-info)))
    )
      (map-set event-participations
        { customer-id: customer-id, event-id: event-id }
        {
          baseline-usage: baseline-usage,
          actual-usage: actual-usage,
          reduction-achieved: reduction-achieved,
          compensation-earned: compensation-earned,
          participation-confirmed: true,
          devices-adjusted: devices-adjusted
        }
      )

      ;; Update customer enrollment stats
      (map-set customer-enrollments
        { customer-id: customer-id }
        (merge enrollment
          {
            participation-history: (+ (get participation-history enrollment) u1),
            total-compensation: (+ (get total-compensation enrollment) compensation-earned)
          }
        )
      )

      ;; Update event stats
      (map-set demand-response-events
        { event-id: event-id }
        (merge event-info
          {
            total-participants: (+ (get total-participants event-info) u1),
            total-reduction-achieved: (+ (get total-reduction-achieved event-info) reduction-achieved)
          }
        )
      )

      (ok compensation-earned)
    )
  )
)

;; Register controllable device
(define-public (register-device (customer-id uint) (device-type (string-ascii 20)) (device-id (string-ascii 50)) (max-adjustment uint))
  (let ((enrollment (unwrap! (map-get? customer-enrollments { customer-id: customer-id }) ERR-NOT-ENROLLED)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (get enrolled enrollment) ERR-NOT-ENROLLED)
    (asserts! (<= max-adjustment u100) ERR-INVALID-EVENT)

    (map-set device-controls
      { customer-id: customer-id, device-type: device-type }
      {
        device-id: device-id,
        controllable: true,
        max-adjustment: max-adjustment,
        current-status: "normal",
        last-adjustment: u0
      }
    )
    (ok true)
  )
)

;; Update grid conditions
(define-public (update-grid-conditions (timestamp uint) (total-demand uint) (available-capacity uint))
  (let ((reserve-margin (if (> available-capacity u0)
                          (/ (* (- available-capacity total-demand) u100) available-capacity)
                          u0)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (let ((alert-level (if (< reserve-margin u5)
                         "emergency"
                         (if (< reserve-margin u10)
                           "warning"
                           (if (< reserve-margin u15)
                             "watch"
                             "normal"
                           )
                         )
                       )))
      (map-set grid-conditions
        { timestamp: timestamp }
        {
          total-demand: total-demand,
          available-capacity: available-capacity,
          reserve-margin: reserve-margin,
          alert-level: alert-level
        }
      )
      (ok alert-level)
    )
  )
)

;; End demand response event
(define-public (end-event (event-id uint))
  (let ((event-info (unwrap! (map-get? demand-response-events { event-id: event-id }) ERR-EVENT-NOT-FOUND)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status event-info) "active") ERR-EVENT-ENDED)

    (map-set demand-response-events
      { event-id: event-id }
      (merge event-info { status: "ended" })
    )
    (ok true)
  )
)

;; Update compensation rates
(define-public (update-compensation-rates (peak-rate uint) (emergency-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set peak-reduction-rate peak-rate)
    (var-set emergency-reduction-rate emergency-rate)
    (ok true)
  )
)

;; Read-only Functions

;; Get customer enrollment info
(define-read-only (get-customer-enrollment (customer-id uint))
  (map-get? customer-enrollments { customer-id: customer-id })
)

;; Get demand response event info
(define-read-only (get-event-info (event-id uint))
  (map-get? demand-response-events { event-id: event-id })
)

;; Get event participation
(define-read-only (get-event-participation (customer-id uint) (event-id uint))
  (map-get? event-participations { customer-id: customer-id, event-id: event-id })
)

;; Get device controls
(define-read-only (get-device-controls (customer-id uint) (device-type (string-ascii 20)))
  (map-get? device-controls { customer-id: customer-id, device-type: device-type })
)

;; Get current grid conditions
(define-read-only (get-grid-conditions (timestamp uint))
  (map-get? grid-conditions { timestamp: timestamp })
)

;; Get program statistics
(define-read-only (get-program-stats)
  {
    total-events: (var-get total-events),
    total-participants: (var-get total-participants),
    current-event-id: (var-get current-event-id),
    peak-rate: (var-get peak-reduction-rate),
    emergency-rate: (var-get emergency-reduction-rate)
  }
)

;; Check if customer is enrolled
(define-read-only (is-customer-enrolled (customer-id uint))
  (default-to false (get enrolled (map-get? customer-enrollments { customer-id: customer-id })))
)

;; Get active events
(define-read-only (get-current-event)
  (if (> (var-get current-event-id) u0)
    (map-get? demand-response-events { event-id: (var-get current-event-id) })
    none
  )
)

;; Calculate potential compensation
(define-read-only (calculate-potential-compensation (baseline-usage uint) (target-usage uint) (event-type (string-ascii 20)))
  (let ((reduction (if (< target-usage baseline-usage) (- baseline-usage target-usage) u0)))
    (let ((rate (if (is-eq event-type "emergency")
                   (var-get emergency-reduction-rate)
                   (var-get peak-reduction-rate))))
      (ok (* reduction rate))
    )
  )
)
