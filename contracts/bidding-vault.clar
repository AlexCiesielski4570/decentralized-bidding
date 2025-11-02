;; title: bidding-vault
;; version: 1.0.0
;; summary: Secure vault for holding and releasing assets related to bidding
;; description: A decentralized bidding vault that manages auctions, bids, and secure asset custody

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-AUCTION-NOT-FOUND (err u101))
(define-constant ERR-AUCTION-ENDED (err u102))
(define-constant ERR-AUCTION-ACTIVE (err u103))
(define-constant ERR-BID-TOO-LOW (err u104))
(define-constant ERR-INVALID-AMOUNT (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-ALREADY-CLAIMED (err u107))
(define-constant ERR-NOT-WINNER (err u108))
(define-constant ERR-AUCTION-NOT-ENDED (err u109))
(define-constant ERR-INVALID-DURATION (err u110))
(define-constant MIN-BID-INCREMENT u10)
(define-constant MIN-AUCTION-DURATION u144) ;; ~24 hours in blocks

;; Data Variables
(define-data-var auction-nonce uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee
(define-data-var total-platform-fees uint u0)

;; Data Maps
(define-map auctions
  uint
  {
    creator: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    reserve-price: uint,
    current-bid: uint,
    highest-bidder: (optional principal),
    start-block: uint,
    end-block: uint,
    ended: bool,
    claimed: bool
  }
)

(define-map bids
  { auction-id: uint, bidder: principal }
  { amount: uint, timestamp: uint }
)

(define-map user-balances
  principal
  uint
)

(define-map auction-bid-count
  uint
  uint
)

;; Private Functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (update-balance (user principal) (amount uint) (add bool))
  (let ((current-balance (default-to u0 (map-get? user-balances user))))
    (if add
      (map-set user-balances user (+ current-balance amount))
      (if (>= current-balance amount)
        (map-set user-balances user (- current-balance amount))
        false
      )
    )
  )
)

;; Read-Only Functions

(define-read-only (get-auction (auction-id uint))
  (map-get? auctions auction-id)
)

(define-read-only (get-bid (auction-id uint) (bidder principal))
  (map-get? bids { auction-id: auction-id, bidder: bidder })
)

(define-read-only (get-user-balance (user principal))
  (default-to u0 (map-get? user-balances user))
)

(define-read-only (get-auction-nonce)
  (var-get auction-nonce)
)

(define-read-only (get-platform-fees)
  (var-get total-platform-fees)
)

(define-read-only (get-bid-count (auction-id uint))
  (default-to u0 (map-get? auction-bid-count auction-id))
)

(define-read-only (is-auction-active (auction-id uint))
  (match (map-get? auctions auction-id)
    auction (and 
              (>= stacks-block-height (get start-block auction))
              (< stacks-block-height (get end-block auction))
              (not (get ended auction))
            )
    false
  )
)

(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

;; Public Functions

(define-public (create-auction (title (string-ascii 100)) (description (string-ascii 500)) (reserve-price uint) (duration uint))
  (let
    (
      (auction-id (var-get auction-nonce))
      (start-block stacks-block-height)
      (end-block (+ stacks-block-height duration))
    )
    (asserts! (> reserve-price u0) ERR-INVALID-AMOUNT)
    (asserts! (>= duration MIN-AUCTION-DURATION) ERR-INVALID-DURATION)
    (map-set auctions auction-id {
      creator: tx-sender,
      title: title,
      description: description,
      reserve-price: reserve-price,
      current-bid: u0,
      highest-bidder: none,
      start-block: start-block,
      end-block: end-block,
      ended: false,
      claimed: false
    })
    (var-set auction-nonce (+ auction-id u1))
    (ok auction-id)
  )
)

(define-public (place-bid (auction-id uint) (bid-amount uint))
  (let
    (
      (auction (unwrap! (map-get? auctions auction-id) ERR-AUCTION-NOT-FOUND))
      (current-highest (get current-bid auction))
      (min-bid (if (> current-highest u0)
                  (+ current-highest MIN-BID-INCREMENT)
                  (get reserve-price auction)))
    )
    (asserts! (is-auction-active auction-id) ERR-AUCTION-ENDED)
    (asserts! (>= bid-amount min-bid) ERR-BID-TOO-LOW)
    (asserts! (>= (stx-get-balance tx-sender) bid-amount) ERR-INSUFFICIENT-BALANCE)
    
    ;; Transfer bid amount to contract
    (try! (stx-transfer? bid-amount tx-sender (as-contract tx-sender)))
    
    ;; Refund previous highest bidder if exists
    (match (get highest-bidder auction)
      prev-bidder (try! (as-contract (stx-transfer? current-highest tx-sender prev-bidder)))
      true
    )
    
    ;; Update auction with new highest bid
    (map-set auctions auction-id (merge auction {
      current-bid: bid-amount,
      highest-bidder: (some tx-sender)
    }))
    
    ;; Record bid
    (map-set bids
      { auction-id: auction-id, bidder: tx-sender }
      { amount: bid-amount, timestamp: stacks-block-height }
    )
    
    ;; Increment bid count
    (map-set auction-bid-count auction-id 
      (+ (default-to u0 (map-get? auction-bid-count auction-id)) u1)
    )
    
    (ok true)
  )
)

(define-public (end-auction (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? auctions auction-id) ERR-AUCTION-NOT-FOUND))
    )
    (asserts! (or 
                (is-eq tx-sender (get creator auction))
                (>= stacks-block-height (get end-block auction))
              ) ERR-NOT-AUTHORIZED)
    (asserts! (not (get ended auction)) ERR-AUCTION-ENDED)
    (map-set auctions auction-id (merge auction { ended: true }))
    (ok true)
  )
)

(define-public (claim-winnings (auction-id uint))
  (let
    (
      (auction (unwrap! (map-get? auctions auction-id) ERR-AUCTION-NOT-FOUND))
      (winner (unwrap! (get highest-bidder auction) ERR-NOT-WINNER))
      (winning-bid (get current-bid auction))
      (platform-fee (calculate-platform-fee winning-bid))
      (creator-payout (- winning-bid platform-fee))
    )
    (asserts! (get ended auction) ERR-AUCTION-NOT-ENDED)
    (asserts! (not (get claimed auction)) ERR-ALREADY-CLAIMED)
    (asserts! (is-eq tx-sender (get creator auction)) ERR-NOT-AUTHORIZED)
    
    ;; Transfer funds to creator minus platform fee
    (try! (as-contract (stx-transfer? creator-payout tx-sender (get creator auction))))
    
    ;; Update platform fees
    (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
    
    ;; Mark as claimed
    (map-set auctions auction-id (merge auction { claimed: true }))
    (ok true)
  )
)

(define-public (withdraw-platform-fees)
  (let
    (
      (fees (var-get total-platform-fees))
    )
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> fees u0) ERR-INVALID-AMOUNT)
    (try! (as-contract (stx-transfer? fees tx-sender CONTRACT-OWNER)))
    (var-set total-platform-fees u0)
    (ok fees)
  )
)

(define-public (update-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee u10) ERR-INVALID-AMOUNT) ;; Max 10% fee
    (var-set platform-fee-percentage new-fee)
    (ok true)
  )
)

