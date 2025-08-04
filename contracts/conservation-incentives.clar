;; Energy Conservation Incentive Contract
;; Rewards customers for reducing energy and water consumption

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-INVALID-CUSTOMER (err u301))
(define-constant ERR-INVALID-SAVINGS (err u302))
(define-constant ERR-REWARD-CLAIMED (err u303))
(define-constant ERR-INSUFFICIENT-FUNDS (err u304))
(define-constant ERR-INVALID-GOAL (err u305))

;; Data Variables
(define-data-var total-rewards-distributed uint u0)
(define-data-var reward-pool uint u1000000) ;; 1M micro-STX reward pool
(define-data-var min-savings-threshold uint u5) ;; 5% minimum savings required

;; Reward rates (micro-STX per percentage point saved)
(define-data-var electricity-reward-rate uint u1000) ;; 0.001 STX per % saved
(define-data-var water-reward-rate uint u800) ;; 0.0008 STX per % saved
(define-data-var gas-reward-rate uint u600) ;; 0.0006 STX per % saved

;; Data Maps
(define-map customer-baselines
  { customer-id: uint, utility-type: (string-ascii 20) }
  {
    baseline-usage: uint,
    baseline-period: uint,
    established-date: uint
  }
)

(define-map conservation-goals
  { customer-id: uint, period-id: uint }
  {
    electricity-goal: uint, ;; percentage reduction target
    water-goal: uint,
    gas-goal: uint,
    goal-set-date: uint
  }
)

(define-map conservation-achievements
  { customer-id: uint, period-id: uint }
  {
    electricity-saved: uint, ;; percentage saved
    water-saved: uint,
    gas-saved: uint,
    total-reward: uint,
    claimed: bool,
    achievement-date: uint
  }
)

(define-map customer-conservation-stats
  { customer-id: uint }
  {
    total-periods-participated: uint,
    total-rewards-earned: uint,
    best-electricity-savings: uint,
    best-water-savings: uint,
    best-gas-savings: uint,
    conservation-tier: (string-ascii 10)
  }
)

(define-map leaderboard-entries
  { period-id: uint, rank: uint }
  {
    customer-id: uint,
    total-savings-percentage: uint,
    reward-amount: uint
  }
)

;; Public Functions

;; Establish baseline usage for a customer
(define-public (establish-baseline (customer-id uint) (utility-type (string-ascii 20))
                                  (baseline-usage uint) (baseline-period uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> customer-id u0) ERR-INVALID-CUSTOMER)
    (asserts! (> baseline-usage u0) ERR-INVALID-SAVINGS)

    (map-set customer-baselines
      { customer-id: customer-id, utility-type: utility-type }
      {
        baseline-usage: baseline-usage,
        baseline-period: baseline-period,
        established-date: block-height
      }
    )
    (ok baseline-usage)
  )
)

;; Set conservation goals for a customer
(define-public (set-conservation-goals (customer-id uint) (period-id uint)
                                      (electricity-goal uint) (water-goal uint) (gas-goal uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> customer-id u0) ERR-INVALID-CUSTOMER)
    (asserts! (<= electricity-goal u50) ERR-INVALID-GOAL) ;; Max 50% reduction goal
    (asserts! (<= water-goal u50) ERR-INVALID-GOAL)
    (asserts! (<= gas-goal u50) ERR-INVALID-GOAL)

    (map-set conservation-goals
      { customer-id: customer-id, period-id: period-id }
      {
        electricity-goal: electricity-goal,
        water-goal: water-goal,
        gas-goal: gas-goal,
        goal-set-date: block-height
      }
    )
    (ok true)
  )
)

;; Calculate and record conservation achievement
(define-public (record-conservation-achievement (customer-id uint) (period-id uint)
                                               (current-electricity-usage uint) (current-water-usage uint) (current-gas-usage uint))
  (let (
    (electricity-baseline (get baseline-usage (unwrap! (map-get? customer-baselines { customer-id: customer-id, utility-type: "electricity" }) ERR-INVALID-CUSTOMER)))
    (water-baseline (get baseline-usage (unwrap! (map-get? customer-baselines { customer-id: customer-id, utility-type: "water" }) ERR-INVALID-CUSTOMER)))
    (gas-baseline (get baseline-usage (unwrap! (map-get? customer-baselines { customer-id: customer-id, utility-type: "gas" }) ERR-INVALID-CUSTOMER)))
  )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)

    (let (
      (electricity-saved (if (< current-electricity-usage electricity-baseline)
                           (/ (* (- electricity-baseline current-electricity-usage) u100) electricity-baseline)
                           u0))
      (water-saved (if (< current-water-usage water-baseline)
                     (/ (* (- water-baseline current-water-usage) u100) water-baseline)
                     u0))
      (gas-saved (if (< current-gas-usage gas-baseline)
                   (/ (* (- gas-baseline current-gas-usage) u100) gas-baseline)
                   u0))
    )
      (let (
        (electricity-reward (if (>= electricity-saved (var-get min-savings-threshold))
                              (* electricity-saved (var-get electricity-reward-rate))
                              u0))
        (water-reward (if (>= water-saved (var-get min-savings-threshold))
                        (* water-saved (var-get water-reward-rate))
                        u0))
        (gas-reward (if (>= gas-saved (var-get min-savings-threshold))
                      (* gas-saved (var-get gas-reward-rate))
                      u0))
      )
        (let ((total-reward (+ electricity-reward (+ water-reward gas-reward))))
          (map-set conservation-achievements
            { customer-id: customer-id, period-id: period-id }
            {
              electricity-saved: electricity-saved,
              water-saved: water-saved,
              gas-saved: gas-saved,
              total-reward: total-reward,
              claimed: false,
              achievement-date: block-height
            }
          )

          ;; Update customer stats
          (update-customer-stats customer-id electricity-saved water-saved gas-saved total-reward)
          (ok total-reward)
        )
      )
    )
  )
)

;; Claim conservation reward
(define-public (claim-reward (customer-id uint) (period-id uint))
  (let ((achievement (unwrap! (map-get? conservation-achievements { customer-id: customer-id, period-id: period-id }) ERR-INVALID-CUSTOMER)))
    (asserts! (not (get claimed achievement)) ERR-REWARD-CLAIMED)
    (asserts! (>= (var-get reward-pool) (get total-reward achievement)) ERR-INSUFFICIENT-FUNDS)

    ;; Mark as claimed
    (map-set conservation-achievements
      { customer-id: customer-id, period-id: period-id }
      (merge achievement { claimed: true })
    )

    ;; Update reward pool and total distributed
    (var-set reward-pool (- (var-get reward-pool) (get total-reward achievement)))
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) (get total-reward achievement)))

    ;; Transfer reward (in a real implementation, this would transfer STX)
    (ok (get total-reward achievement))
  )
)

;; Add funds to reward pool
(define-public (add-to-reward-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set reward-pool (+ (var-get reward-pool) amount))
    (ok (var-get reward-pool))
  )
)

;; Update reward rates
(define-public (update-reward-rates (electricity-rate uint) (water-rate uint) (gas-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set electricity-reward-rate electricity-rate)
    (var-set water-reward-rate water-rate)
    (var-set gas-reward-rate gas-rate)
    (ok true)
  )
)

;; Private Functions

;; Update customer conservation statistics
(define-private (update-customer-stats (customer-id uint) (electricity-saved uint) (water-saved uint) (gas-saved uint) (reward-amount uint))
  (let ((current-stats (default-to
                         { total-periods-participated: u0, total-rewards-earned: u0,
                           best-electricity-savings: u0, best-water-savings: u0, best-gas-savings: u0,
                           conservation-tier: "bronze" }
                         (map-get? customer-conservation-stats { customer-id: customer-id }))))
    (map-set customer-conservation-stats
      { customer-id: customer-id }
      {
        total-periods-participated: (+ (get total-periods-participated current-stats) u1),
        total-rewards-earned: (+ (get total-rewards-earned current-stats) reward-amount),
        best-electricity-savings: (if (> electricity-saved (get best-electricity-savings current-stats))
                                     electricity-saved
                                     (get best-electricity-savings current-stats)),
        best-water-savings: (if (> water-saved (get best-water-savings current-stats))
                              water-saved
                              (get best-water-savings current-stats)),
        best-gas-savings: (if (> gas-saved (get best-gas-savings current-stats))
                            gas-saved
                            (get best-gas-savings current-stats)),
        conservation-tier: (calculate-tier (+ (get total-rewards-earned current-stats) reward-amount))
      }
    )
  )
)

;; Calculate conservation tier based on total rewards earned
(define-private (calculate-tier (total-rewards uint))
  (if (>= total-rewards u100000) ;; 0.1 STX
    "platinum"
    (if (>= total-rewards u50000) ;; 0.05 STX
      "gold"
      (if (>= total-rewards u20000) ;; 0.02 STX
        "silver"
        "bronze"
      )
    )
  )
)

;; Read-only Functions

;; Get customer baseline
(define-read-only (get-customer-baseline (customer-id uint) (utility-type (string-ascii 20)))
  (map-get? customer-baselines { customer-id: customer-id, utility-type: utility-type })
)

;; Get conservation goals
(define-read-only (get-conservation-goals (customer-id uint) (period-id uint))
  (map-get? conservation-goals { customer-id: customer-id, period-id: period-id })
)

;; Get conservation achievement
(define-read-only (get-conservation-achievement (customer-id uint) (period-id uint))
  (map-get? conservation-achievements { customer-id: customer-id, period-id: period-id })
)

;; Get customer conservation stats
(define-read-only (get-customer-stats (customer-id uint))
  (map-get? customer-conservation-stats { customer-id: customer-id })
)

;; Get reward pool status
(define-read-only (get-reward-pool-status)
  {
    current-pool: (var-get reward-pool),
    total-distributed: (var-get total-rewards-distributed),
    min-threshold: (var-get min-savings-threshold)
  }
)

;; Get reward rates
(define-read-only (get-reward-rates)
  {
    electricity: (var-get electricity-reward-rate),
    water: (var-get water-reward-rate),
    gas: (var-get gas-reward-rate)
  }
)

;; Calculate potential reward
(define-read-only (calculate-potential-reward (customer-id uint) (electricity-usage uint) (water-usage uint) (gas-usage uint))
  (let (
    (electricity-baseline (default-to u0 (get baseline-usage (map-get? customer-baselines { customer-id: customer-id, utility-type: "electricity" }))))
    (water-baseline (default-to u0 (get baseline-usage (map-get? customer-baselines { customer-id: customer-id, utility-type: "water" }))))
    (gas-baseline (default-to u0 (get baseline-usage (map-get? customer-baselines { customer-id: customer-id, utility-type: "gas" }))))
  )
    (let (
      (electricity-saved (if (and (> electricity-baseline u0) (< electricity-usage electricity-baseline))
                           (/ (* (- electricity-baseline electricity-usage) u100) electricity-baseline)
                           u0))
      (water-saved (if (and (> water-baseline u0) (< water-usage water-baseline))
                     (/ (* (- water-baseline water-usage) u100) water-baseline)
                     u0))
      (gas-saved (if (and (> gas-baseline u0) (< gas-usage gas-baseline))
                   (/ (* (- gas-baseline gas-usage) u100) gas-baseline)
                   u0))
    )
      (let (
        (electricity-reward (if (>= electricity-saved (var-get min-savings-threshold))
                              (* electricity-saved (var-get electricity-reward-rate))
                              u0))
        (water-reward (if (>= water-saved (var-get min-savings-threshold))
                        (* water-saved (var-get water-reward-rate))
                        u0))
        (gas-reward (if (>= gas-saved (var-get min-savings-threshold))
                      (* gas-saved (var-get gas-reward-rate))
                      u0))
      )
        (ok (+ electricity-reward (+ water-reward gas-reward)))
      )
    )
  )
)
