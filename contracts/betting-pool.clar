;; Betting Pool Contract
;; Create betting pools, integrate sports data oracles, and distribute winnings automatically

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_POOL_NOT_FOUND (err u101))
(define-constant ERR_EVENT_NOT_FOUND (err u102))
(define-constant ERR_BET_NOT_FOUND (err u103))
(define-constant ERR_INVALID_AMOUNT (err u104))
(define-constant ERR_BETTING_CLOSED (err u105))
(define-constant ERR_EVENT_COMPLETED (err u106))
(define-constant ERR_INSUFFICIENT_LIQUIDITY (err u107))
(define-constant ERR_INVALID_SELECTION (err u108))
(define-constant ERR_ALREADY_SETTLED (err u109))

;; Status constants
(define-constant POOL_ACTIVE u0)
(define-constant POOL_PAUSED u1)
(define-constant POOL_CLOSED u2)

(define-constant EVENT_UPCOMING u0)
(define-constant EVENT_LIVE u1)
(define-constant EVENT_COMPLETED u2)
(define-constant EVENT_CANCELLED u3)

(define-constant BET_ACTIVE u0)
(define-constant BET_WON u1)
(define-constant BET_LOST u2)
(define-constant BET_REFUNDED u3)

;; Bet types
(define-constant BET_MONEYLINE u0)
(define-constant BET_SPREAD u1)
(define-constant BET_TOTAL u2)
(define-constant BET_PROP u3)

;; Data Variables
(define-data-var next-pool-id uint u1)
(define-data-var next-event-id uint u1)
(define-data-var next-bet-id uint u1)
(define-data-var next-oracle-id uint u1)
(define-data-var total-pools uint u0)
(define-data-var total-volume uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% platform fee

;; Data Maps
(define-map betting-pools
  { pool-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 300),
    creator: principal,
    min-liquidity: uint,
    current-liquidity: uint,
    house-edge: uint,
    total-volume: uint,
    total-bets: uint,
    status: uint,
    created-at: uint,
    expires-at: uint
  }
)

(define-map sports-events
  { event-id: uint }
  {
    pool-id: uint,
    name: (string-ascii 100),
    sport: (string-ascii 50),
    league: (string-ascii 50),
    team-a: (string-ascii 50),
    team-b: (string-ascii 50),
    start-time: uint,
    end-time: (optional uint),
    status: uint,
    winning-selection: (optional uint),
    team-a-score: (optional uint),
    team-b-score: (optional uint),
    oracle-confirmed: bool
  }
)

(define-map betting-odds
  { event-id: uint, bet-type: uint, selection: uint }
  {
    odds: uint,
    total-backing: uint,
    bet-count: uint,
    last-updated: uint
  }
)

(define-map user-bets
  { bet-id: uint }
  {
    bettor: principal,
    pool-id: uint,
    event-id: uint,
    bet-type: uint,
    selection: uint,
    amount: uint,
    odds: uint,
    potential-payout: uint,
    status: uint,
    placed-at: uint,
    settled-at: (optional uint)
  }
)

(define-map pool-liquidity
  { pool-id: uint, provider: principal }
  {
    amount: uint,
    share-percentage: uint,
    earnings: uint,
    provided-at: uint
  }
)

(define-map oracle-providers
  { oracle-id: uint }
  {
    provider: principal,
    name: (string-ascii 100),
    reputation-score: uint,
    total-reports: uint,
    accurate-reports: uint,
    stake: uint,
    active: bool,
    registered-at: uint
  }
)

(define-map event-results
  { event-id: uint, oracle-id: uint }
  {
    winning-selection: uint,
    team-a-score: uint,
    team-b-score: uint,
    reported-at: uint,
    confidence: uint
  }
)

(define-map bettor-stats
  { bettor: principal }
  {
    total-bets: uint,
    total-wagered: uint,
    total-won: uint,
    win-percentage: uint,
    current-streak: uint,
    longest-streak: uint
  }
)

;; Public Functions

;; Create a new betting pool
(define-public (create-betting-pool
    (name (string-ascii 100))
    (description (string-ascii 300))
    (min-liquidity uint)
    (house-edge uint)
    (expires-at uint))
  (let
    (
      (pool-id (var-get next-pool-id))
    )
    (asserts! (> min-liquidity u0) ERR_INVALID_AMOUNT)
    (asserts! (<= house-edge u1000) ERR_INVALID_AMOUNT) ;; Max 10% house edge
    (asserts! (> expires-at block-height) ERR_BETTING_CLOSED)
    
    (map-set betting-pools
      { pool-id: pool-id }
      {
        name: name,
        description: description,
        creator: tx-sender,
        min-liquidity: min-liquidity,
        current-liquidity: u0,
        house-edge: house-edge,
        total-volume: u0,
        total-bets: u0,
        status: POOL_ACTIVE,
        created-at: block-height,
        expires-at: expires-at
      }
    )
    
    (var-set next-pool-id (+ pool-id u1))
    (var-set total-pools (+ (var-get total-pools) u1))
    
    (ok pool-id)
  )
)

;; Provide liquidity to a betting pool
(define-public (provide-liquidity (pool-id uint) (amount uint))
  (let
    (
      (pool-data (unwrap! (map-get? betting-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
      (current-liquidity (+ (get current-liquidity pool-data) amount))
      (share-percentage (if (> (get current-liquidity pool-data) u0)
                         (/ (* amount u10000) current-liquidity)
                         u10000)) ;; 100% if first provider
    )
    (asserts! (is-eq (get status pool-data) POOL_ACTIVE) ERR_BETTING_CLOSED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer liquidity to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Update pool liquidity
    (map-set betting-pools
      { pool-id: pool-id }
      (merge pool-data { current-liquidity: current-liquidity })
    )
    
    ;; Record liquidity provision
    (map-set pool-liquidity
      { pool-id: pool-id, provider: tx-sender }
      {
        amount: amount,
        share-percentage: share-percentage,
        earnings: u0,
        provided-at: block-height
      }
    )
    
    (ok true)
  )
)

;; Create a new sports event
(define-public (create-sports-event
    (pool-id uint)
    (name (string-ascii 100))
    (sport (string-ascii 50))
    (league (string-ascii 50))
    (team-a (string-ascii 50))
    (team-b (string-ascii 50))
    (start-time uint))
  (let
    (
      (event-id (var-get next-event-id))
      (pool-data (unwrap! (map-get? betting-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
    )
    (asserts! (is-eq (get creator pool-data) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> start-time block-height) ERR_BETTING_CLOSED)
    
    (map-set sports-events
      { event-id: event-id }
      {
        pool-id: pool-id,
        name: name,
        sport: sport,
        league: league,
        team-a: team-a,
        team-b: team-b,
        start-time: start-time,
        end-time: none,
        status: EVENT_UPCOMING,
        winning-selection: none,
        team-a-score: none,
        team-b-score: none,
        oracle-confirmed: false
      }
    )
    
    ;; Initialize betting odds
    (map-set betting-odds
      { event-id: event-id, bet-type: BET_MONEYLINE, selection: u0 }
      { odds: u2000, total-backing: u0, bet-count: u0, last-updated: block-height }
    )
    (map-set betting-odds
      { event-id: event-id, bet-type: BET_MONEYLINE, selection: u1 }
      { odds: u2000, total-backing: u0, bet-count: u0, last-updated: block-height }
    )
    
    (var-set next-event-id (+ event-id u1))
    
    (ok event-id)
  )
)

;; Place a bet on a sports event
(define-public (place-bet
    (pool-id uint)
    (event-id uint)
    (bet-type uint)
    (selection uint)
    (amount uint))
  (let
    (
      (bet-id (var-get next-bet-id))
      (pool-data (unwrap! (map-get? betting-pools { pool-id: pool-id }) ERR_POOL_NOT_FOUND))
      (event-data (unwrap! (map-get? sports-events { event-id: event-id }) ERR_EVENT_NOT_FOUND))
      (odds-data (unwrap! (map-get? betting-odds { event-id: event-id, bet-type: bet-type, selection: selection }) ERR_INVALID_SELECTION))
      (potential-payout (/ (* amount (get odds odds-data)) u1000))
    )
    (asserts! (is-eq (get status pool-data) POOL_ACTIVE) ERR_BETTING_CLOSED)
    (asserts! (is-eq (get status event-data) EVENT_UPCOMING) ERR_EVENT_COMPLETED)
    (asserts! (< block-height (get start-time event-data)) ERR_BETTING_CLOSED)
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (asserts! (>= (get current-liquidity pool-data) potential-payout) ERR_INSUFFICIENT_LIQUIDITY)
    
    ;; Transfer bet amount to contract
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    
    ;; Create bet record
    (map-set user-bets
      { bet-id: bet-id }
      {
        bettor: tx-sender,
        pool-id: pool-id,
        event-id: event-id,
        bet-type: bet-type,
        selection: selection,
        amount: amount,
        odds: (get odds odds-data),
        potential-payout: potential-payout,
        status: BET_ACTIVE,
        placed-at: block-height,
        settled-at: none
      }
    )
    
    ;; Update odds and pool stats
    (map-set betting-odds
      { event-id: event-id, bet-type: bet-type, selection: selection }
      (merge odds-data {
        total-backing: (+ (get total-backing odds-data) amount),
        bet-count: (+ (get bet-count odds-data) u1),
        last-updated: block-height
      })
    )
    
    (map-set betting-pools
      { pool-id: pool-id }
      (merge pool-data {
        total-volume: (+ (get total-volume pool-data) amount),
        total-bets: (+ (get total-bets pool-data) u1)
      })
    )
    
    ;; Update bettor stats
    (update-bettor-stats tx-sender amount)
    
    (var-set next-bet-id (+ bet-id u1))
    (var-set total-volume (+ (var-get total-volume) amount))
    
    (ok bet-id)
  )
)

;; Submit event result (oracle function)
(define-public (submit-event-result
    (event-id uint)
    (winning-selection uint)
    (team-a-score uint)
    (team-b-score uint))
  (let
    (
      (oracle-id (var-get next-oracle-id))
      (event-data (unwrap! (map-get? sports-events { event-id: event-id }) ERR_EVENT_NOT_FOUND))
    )
    ;; Simple oracle - in production would verify oracle credentials
    (asserts! (is-eq (get status event-data) EVENT_LIVE) ERR_EVENT_COMPLETED)
    
    ;; Record oracle result
    (map-set event-results
      { event-id: event-id, oracle-id: oracle-id }
      {
        winning-selection: winning-selection,
        team-a-score: team-a-score,
        team-b-score: team-b-score,
        reported-at: block-height,
        confidence: u100
      }
    )
    
    ;; Update event with result
    (map-set sports-events
      { event-id: event-id }
      (merge event-data {
        status: EVENT_COMPLETED,
        winning-selection: (some winning-selection),
        team-a-score: (some team-a-score),
        team-b-score: (some team-b-score),
        oracle-confirmed: true,
        end-time: (some block-height)
      })
    )
    
    (var-set next-oracle-id (+ oracle-id u1))
    
    (ok true)
  )
)

;; Settle bets for a completed event
(define-public (settle-event-bets (event-id uint))
  (let
    (
      (event-data (unwrap! (map-get? sports-events { event-id: event-id }) ERR_EVENT_NOT_FOUND))
      (winning-selection (unwrap! (get winning-selection event-data) ERR_EVENT_COMPLETED))
    )
    (asserts! (is-eq (get status event-data) EVENT_COMPLETED) ERR_EVENT_COMPLETED)
    (asserts! (get oracle-confirmed event-data) ERR_EVENT_COMPLETED)
    
    ;; In a full implementation, this would iterate through all bets for the event
    ;; For now, we'll mark the function as available for individual bet settlement
    
    (ok true)
  )
)

;; Settle individual bet
(define-public (settle-bet (bet-id uint))
  (let
    (
      (bet-data (unwrap! (map-get? user-bets { bet-id: bet-id }) ERR_BET_NOT_FOUND))
      (event-data (unwrap! (map-get? sports-events { event-id: (get event-id bet-data) }) ERR_EVENT_NOT_FOUND))
      (winning-selection (unwrap! (get winning-selection event-data) ERR_EVENT_COMPLETED))
    )
    (asserts! (is-eq (get status bet-data) BET_ACTIVE) ERR_ALREADY_SETTLED)
    (asserts! (is-eq (get status event-data) EVENT_COMPLETED) ERR_EVENT_COMPLETED)
    
    (if (is-eq (get selection bet-data) winning-selection)
      ;; Winning bet - pay out
      (begin
        (try! (as-contract (stx-transfer? (get potential-payout bet-data) tx-sender (get bettor bet-data))))
        (map-set user-bets
          { bet-id: bet-id }
          (merge bet-data { status: BET_WON, settled-at: (some block-height) })
        )
      )
      ;; Losing bet - mark as lost
      (map-set user-bets
        { bet-id: bet-id }
        (merge bet-data { status: BET_LOST, settled-at: (some block-height) })
      )
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get betting pool information
(define-read-only (get-betting-pool (pool-id uint))
  (map-get? betting-pools { pool-id: pool-id })
)

;; Get sports event information
(define-read-only (get-sports-event (event-id uint))
  (map-get? sports-events { event-id: event-id })
)

;; Get betting odds
(define-read-only (get-betting-odds (event-id uint) (bet-type uint) (selection uint))
  (map-get? betting-odds { event-id: event-id, bet-type: bet-type, selection: selection })
)

;; Get user bet
(define-read-only (get-user-bet (bet-id uint))
  (map-get? user-bets { bet-id: bet-id })
)

;; Get bettor statistics
(define-read-only (get-bettor-stats (bettor principal))
  (map-get? bettor-stats { bettor: bettor })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-pools: (var-get total-pools),
    total-volume: (var-get total-volume),
    platform-fee-rate: (var-get platform-fee-rate),
    active-events: (- (var-get next-event-id) u1),
    total-bets: (- (var-get next-bet-id) u1)
  }
)

;; Check if event betting is open
(define-read-only (is-betting-open (event-id uint))
  (match (map-get? sports-events { event-id: event-id })
    event-data (and 
                 (is-eq (get status event-data) EVENT_UPCOMING)
                 (< block-height (get start-time event-data))
               )
    false
  )
)

;; Private Functions

;; Update bettor statistics
(define-private (update-bettor-stats (bettor principal) (amount uint))
  (let
    (
      (current-stats (default-to
        {
          total-bets: u0,
          total-wagered: u0,
          total-won: u0,
          win-percentage: u0,
          current-streak: u0,
          longest-streak: u0
        }
        (map-get? bettor-stats { bettor: bettor })
      ))
    )
    (map-set bettor-stats
      { bettor: bettor }
      (merge current-stats {
        total-bets: (+ (get total-bets current-stats) u1),
        total-wagered: (+ (get total-wagered current-stats) amount)
      })
    )
  )
)

;; Calculate dynamic odds (simplified)
(define-private (calculate-new-odds (current-odds uint) (backing-amount uint) (total-liquidity uint))
  (let
    (
      (demand-factor (/ (* backing-amount u1000) total-liquidity))
    )
    (if (> demand-factor u100)
      (- current-odds (/ demand-factor u10))
      current-odds
    )
  )
)
