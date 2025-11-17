;; Transport Fleet Cooperative Smart Contract
;; Community-owned bus fleet with token governance and revenue sharing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-proposal-active (err u105))
(define-constant err-proposal-expired (err u106))
(define-constant err-already-voted (err u107))
(define-constant err-unauthorized (err u108))
(define-constant err-invalid-status (err u109))
(define-constant err-no-dividend (err u110))
(define-constant err-not-initialized (err u111))
(define-constant err-already-initialized (err u112))

;; Token supply configuration
(define-constant total-token-supply u1000000)
(define-constant minimum-quorum u510000) ;; 51% of total supply

;; Vehicle status codes
(define-constant status-active u1)
(define-constant status-inactive u2)
(define-constant status-maintenance u3)
(define-constant status-retired u4)

;; Proposal types
(define-constant proposal-type-expansion u1)
(define-constant proposal-type-route-change u2)
(define-constant proposal-type-fare-adjustment u3)
(define-constant proposal-type-maintenance u4)
(define-constant proposal-type-other u5)

;; Data Variables
(define-data-var cooperative-initialized bool false)
(define-data-var total-vehicles uint u0)
(define-data-var total-proposals uint u0)
(define-data-var total-revenue uint u0)
(define-data-var total-expenses uint u0)
(define-data-var reserve-fund uint u0)
(define-data-var dividend-pool uint u0)
(define-data-var last-dividend-distribution uint u0)
(define-data-var voting-period-blocks uint u1008) ;; ~7 days

;; Data Maps

;; Member management
(define-map members
  principal
  {
    token-balance: uint,
    total-claimed: uint,
    member-since: uint,
    active: bool
  }
)

;; Vehicle fleet tracking
(define-map vehicles
  uint ;; vehicle-id
  {
    registration-number: (string-ascii 20),
    capacity: uint,
    status: uint,
    total-trips: uint,
    total-miles: uint,
    total-revenue: uint,
    maintenance-cost: uint,
    added-at: uint,
    last-maintenance: uint
  }
)

;; Governance proposals
(define-map proposals
  uint ;; proposal-id
  {
    proposer: principal,
    proposal-type: uint,
    description: (string-ascii 256),
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    approved: bool
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-weight: uint, in-favor: bool }
)

;; Dividend tracking per member
(define-map dividends
  principal
  { unclaimed-amount: uint, last-claim-block: uint }
)

;; Trip records
(define-map trip-records
  { vehicle-id: uint, trip-id: uint }
  {
    distance: uint,
    revenue: uint,
    expenses: uint,
    timestamp: uint,
    driver: principal
  }
)

(define-map vehicle-trip-counter
  uint ;; vehicle-id
  uint ;; trip-count
)

;; Read-only functions

(define-read-only (get-member-info (member principal))
  (map-get? members member)
)

(define-read-only (get-member-balance (member principal))
  (default-to u0
    (get token-balance (map-get? members member))
  )
)

(define-read-only (get-vehicle-info (vehicle-id uint))
  (map-get? vehicles vehicle-id)
)

(define-read-only (get-proposal-info (proposal-id uint))
  (map-get? proposals proposal-id)
)

(define-read-only (get-vote-info (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-dividend-info (member principal))
  (map-get? dividends member)
)

(define-read-only (get-cooperative-stats)
  {
    total-vehicles: (var-get total-vehicles),
    total-proposals: (var-get total-proposals),
    total-revenue: (var-get total-revenue),
    total-expenses: (var-get total-expenses),
    reserve-fund: (var-get reserve-fund),
    dividend-pool: (var-get dividend-pool),
    initialized: (var-get cooperative-initialized)
  }
)

(define-read-only (calculate-member-dividend (member principal))
  (let
    (
      (member-data (unwrap! (map-get? members member) u0))
      (token-balance (get token-balance member-data))
      (pool (var-get dividend-pool))
    )
    (/ (* pool token-balance) total-token-supply)
  )
)

(define-read-only (get-trip-record (vehicle-id uint) (trip-id uint))
  (map-get? trip-records { vehicle-id: vehicle-id, trip-id: trip-id })
)

(define-read-only (is-proposal-active (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (and
        (>= stacks-block-height (get start-block proposal))
        (<= stacks-block-height (get end-block proposal))
        (not (get executed proposal))
      )
    false
  )
)

;; Private functions

(define-private (transfer-tokens-internal (from principal) (to principal) (amount uint))
  (let
    (
      (from-data (unwrap! (map-get? members from) err-not-found))
      (to-data (default-to 
        { token-balance: u0, total-claimed: u0, member-since: stacks-block-height, active: true }
        (map-get? members to)
      ))
      (from-balance (get token-balance from-data))
    )
    (asserts! (>= from-balance amount) err-insufficient-balance)
    (map-set members from
      (merge from-data { token-balance: (- from-balance amount) })
    )
    (map-set members to
      (merge to-data { token-balance: (+ (get token-balance to-data) amount) })
    )
    (ok true)
  )
)

;; Public functions

(define-public (initialize-cooperative (founding-members (list 10 principal)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get cooperative-initialized)) err-already-initialized)
    
    (var-set cooperative-initialized true)
    
    ;; Distribute tokens equally among founding members
    (let
      (
        (member-count (len founding-members))
        (tokens-per-member (/ total-token-supply member-count))
      )
      (map distribute-initial-tokens founding-members)
      (ok true)
    )
  )
)

(define-private (distribute-initial-tokens (member principal))
  (let
    (
      (tokens-per-member (/ total-token-supply u10)) ;; Assuming max 10 founding members
    )
    (map-set members member
      {
        token-balance: tokens-per-member,
        total-claimed: u0,
        member-since: stacks-block-height,
        active: true
      }
    )
  )
)

(define-public (register-vehicle (registration (string-ascii 20)) (capacity uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    (asserts! (> capacity u0) err-invalid-amount)
    
    (let
      (
        (vehicle-id (+ (var-get total-vehicles) u1))
      )
      (map-set vehicles vehicle-id
        {
          registration-number: registration,
          capacity: capacity,
          status: status-active,
          total-trips: u0,
          total-miles: u0,
          total-revenue: u0,
          maintenance-cost: u0,
          added-at: stacks-block-height,
          last-maintenance: stacks-block-height
        }
      )
      (map-set vehicle-trip-counter vehicle-id u0)
      (var-set total-vehicles vehicle-id)
      (ok vehicle-id)
    )
  )
)

(define-public (update-vehicle-status (vehicle-id uint) (new-status uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (vehicle (unwrap! (map-get? vehicles vehicle-id) err-not-found))
      )
      (asserts!
        (or
          (is-eq new-status status-active)
          (is-eq new-status status-inactive)
          (is-eq new-status status-maintenance)
          (is-eq new-status status-retired)
        )
        err-invalid-status
      )
      (map-set vehicles vehicle-id
        (merge vehicle { status: new-status })
      )
      (ok true)
    )
  )
)

(define-public (record-trip (vehicle-id uint) (distance uint) (revenue uint) (expenses uint) (driver principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (vehicle (unwrap! (map-get? vehicles vehicle-id) err-not-found))
        (trip-count (default-to u0 (map-get? vehicle-trip-counter vehicle-id)))
        (trip-id (+ trip-count u1))
      )
      (asserts! (is-eq (get status vehicle) status-active) err-invalid-status)
      
      ;; Record trip
      (map-set trip-records
        { vehicle-id: vehicle-id, trip-id: trip-id }
        {
          distance: distance,
          revenue: revenue,
          expenses: expenses,
          timestamp: stacks-block-height,
          driver: driver
        }
      )
      
      ;; Update vehicle stats
      (map-set vehicles vehicle-id
        (merge vehicle
          {
            total-trips: (+ (get total-trips vehicle) u1),
            total-miles: (+ (get total-miles vehicle) distance),
            total-revenue: (+ (get total-revenue vehicle) revenue)
          }
        )
      )
      
      ;; Update trip counter
      (map-set vehicle-trip-counter vehicle-id trip-id)
      
      ;; Update cooperative financials
      (var-set total-revenue (+ (var-get total-revenue) revenue))
      (var-set total-expenses (+ (var-get total-expenses) expenses))
      
      (ok trip-id)
    )
  )
)

(define-public (record-maintenance (vehicle-id uint) (cost uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (vehicle (unwrap! (map-get? vehicles vehicle-id) err-not-found))
      )
      (map-set vehicles vehicle-id
        (merge vehicle
          {
            maintenance-cost: (+ (get maintenance-cost vehicle) cost),
            last-maintenance: stacks-block-height
          }
        )
      )
      (var-set total-expenses (+ (var-get total-expenses) cost))
      (ok true)
    )
  )
)

(define-public (transfer-tokens (to principal) (amount uint))
  (begin
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    (asserts! (> amount u0) err-invalid-amount)
    (transfer-tokens-internal tx-sender to amount)
  )
)

(define-public (submit-proposal (proposal-type uint) (description (string-ascii 256)))
  (begin
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (member-data (unwrap! (map-get? members tx-sender) err-unauthorized))
        (proposal-id (+ (var-get total-proposals) u1))
        (end-block (+ stacks-block-height (var-get voting-period-blocks)))
      )
      (asserts! (> (get token-balance member-data) u0) err-unauthorized)
      
      (map-set proposals proposal-id
        {
          proposer: tx-sender,
          proposal-type: proposal-type,
          description: description,
          votes-for: u0,
          votes-against: u0,
          start-block: stacks-block-height,
          end-block: end-block,
          executed: false,
          approved: false
        }
      )
      (var-set total-proposals proposal-id)
      (ok proposal-id)
    )
  )
)

(define-public (cast-vote (proposal-id uint) (in-favor bool))
  (begin
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
        (member-data (unwrap! (map-get? members tx-sender) err-unauthorized))
        (vote-weight (get token-balance member-data))
      )
      (asserts! (>= stacks-block-height (get start-block proposal)) err-proposal-active)
      (asserts! (<= stacks-block-height (get end-block proposal)) err-proposal-expired)
      (asserts! (not (get executed proposal)) err-proposal-active)
      (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender })) err-already-voted)
      (asserts! (> vote-weight u0) err-unauthorized)
      
      ;; Record vote
      (map-set votes
        { proposal-id: proposal-id, voter: tx-sender }
        { vote-weight: vote-weight, in-favor: in-favor }
      )
      
      ;; Update proposal vote counts
      (if in-favor
        (map-set proposals proposal-id
          (merge proposal { votes-for: (+ (get votes-for proposal) vote-weight) })
        )
        (map-set proposals proposal-id
          (merge proposal { votes-against: (+ (get votes-against proposal) vote-weight) })
        )
      )
      (ok true)
    )
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (begin
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (proposal (unwrap! (map-get? proposals proposal-id) err-not-found))
        (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
      )
      (asserts! (> stacks-block-height (get end-block proposal)) err-proposal-active)
      (asserts! (not (get executed proposal)) err-proposal-active)
      
      (let
        (
          (approved (and
            (>= total-votes minimum-quorum)
            (> (get votes-for proposal) (get votes-against proposal))
          ))
        )
        (map-set proposals proposal-id
          (merge proposal { executed: true, approved: approved })
        )
        (ok approved)
      )
    )
  )
)

(define-public (distribute-dividends)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (revenue (var-get total-revenue))
        (expenses (var-get total-expenses))
        (reserve (var-get reserve-fund))
      )
      (if (> revenue expenses)
        (let
          (
            (profit (- revenue expenses))
            (reserve-allocation (/ (* profit u20) u100)) ;; 20% to reserve
            (dividend-allocation (- profit reserve-allocation))
          )
          (var-set reserve-fund (+ reserve reserve-allocation))
          (var-set dividend-pool dividend-allocation)
          (var-set last-dividend-distribution stacks-block-height)
          (ok dividend-allocation)
        )
        (ok u0)
      )
    )
  )
)

(define-public (claim-dividend)
  (begin
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    
    (let
      (
        (member-data (unwrap! (map-get? members tx-sender) err-not-found))
        (dividend-amount (calculate-member-dividend tx-sender))
        (current-dividend (default-to
          { unclaimed-amount: u0, last-claim-block: u0 }
          (map-get? dividends tx-sender)
        ))
      )
      (asserts! (> dividend-amount u0) err-no-dividend)
      (asserts! (<= dividend-amount (var-get dividend-pool)) err-insufficient-balance)
      
      ;; Update dividend tracking
      (map-set dividends tx-sender
        {
          unclaimed-amount: u0,
          last-claim-block: stacks-block-height
        }
      )
      
      ;; Update member total claimed
      (map-set members tx-sender
        (merge member-data
          { total-claimed: (+ (get total-claimed member-data) dividend-amount) }
        )
      )
      
      ;; Reduce dividend pool
      (var-set dividend-pool (- (var-get dividend-pool) dividend-amount))
      
      (ok dividend-amount)
    )
  )
)

(define-public (allocate-reserve-fund (amount uint) (purpose (string-ascii 128)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get cooperative-initialized) err-not-initialized)
    (asserts! (<= amount (var-get reserve-fund)) err-insufficient-balance)
    
    (var-set reserve-fund (- (var-get reserve-fund) amount))
    (var-set total-expenses (+ (var-get total-expenses) amount))
    (ok true)
  )
)

;; title: fleet-cooperative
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

