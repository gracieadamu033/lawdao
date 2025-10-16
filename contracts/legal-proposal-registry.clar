;; title: legal-proposal-registry
;; version:
;; summary:
;; description:
;; LawDAO - Legal Proposal Registry
;; Manages legal reform proposals, voting, and execution for transparent governance

;; Constants for error handling
(define-constant ERR-PROPOSAL-NOT-FOUND (err u300))
(define-constant ERR-VOTING-PERIOD-EXPIRED (err u301))
(define-constant ERR-INSUFFICIENT-VOTING-POWER (err u302))
(define-constant ERR-PROPOSAL-ALREADY-EXECUTED (err u303))
(define-constant ERR-INVALID-PROPOSAL-STATUS (err u304))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u305))
(define-constant ERR-INVALID-STAKEHOLDER-TYPE (err u306))
(define-constant ERR-QUORUM-NOT-MET (err u307))
(define-constant ERR-ALREADY-VOTED (err u308))
(define-constant ERR-INVALID-VOTING-DEADLINE (err u309))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u310))
(define-constant ERR-DELEGATION-FAILED (err u311))

;; Proposal status constants
(define-constant STATUS-DRAFT "draft")
(define-constant STATUS-REVIEW "review")
(define-constant STATUS-VOTING "voting")
(define-constant STATUS-APPROVED "approved")
(define-constant STATUS-REJECTED "rejected")
(define-constant STATUS-EXECUTED "executed")
(define-constant STATUS-WITHDRAWN "withdrawn")

;; Stakeholder type constants
(define-constant STAKEHOLDER-CITIZEN "citizen")
(define-constant STAKEHOLDER-EXPERT "expert")
(define-constant STAKEHOLDER-OFFICIAL "official")
(define-constant STAKEHOLDER-ORGANIZATION "organization")

;; Contract management
(define-data-var contract-admin principal tx-sender)
(define-data-var proposal-counter uint u0)
(define-data-var total-stakeholders uint u0)
(define-data-var governance-paused bool false)
(define-data-var minimum-voting-period uint u1440) ;; ~1 day in blocks
(define-data-var quorum-threshold uint u51) ;; 51% quorum requirement

;; Data structures

;; Legal reform proposals
(define-map legal-proposals
  { proposal-id: uint }
  {
    title: (string-ascii 200),
    description: (string-utf8 1000),
    category: (string-ascii 50),
    proposer: principal,
    created-at: uint,
    voting-deadline: uint,
    status: (string-ascii 20),
    votes-for: uint,
    votes-against: uint,
    total-participants: uint,
    implementation-date: uint,
    impact-score: uint,
    required-quorum: uint
  }
)

;; Stakeholder profiles
(define-map stakeholders
  { stakeholder: principal }
  {
    stakeholder-type: (string-ascii 30),
    reputation-score: uint,
    proposals-submitted: uint,
    votes-cast: uint,
    delegated-voting-power: uint,
    registered-at: uint,
    active-status: bool,
    voting-weight: uint
  }
)

;; Individual votes on proposals
(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool,
    voting-power: uint,
    cast-at: uint,
    reasoning: (string-utf8 500)
  }
)

;; Voting delegation
(define-map voting-delegations
  { delegator: principal }
  {
    delegate: principal,
    delegation-weight: uint,
    created-at: uint,
    active: bool
  }
)

;; Proposal categories and their weights
(define-map proposal-categories
  { category: (string-ascii 50) }
  {
    weight-multiplier: uint,
    expert-review-required: bool,
    minimum-discussion-period: uint,
    created-at: uint
  }
)

;; Proposal amendments and revisions
(define-map proposal-amendments
  { proposal-id: uint, amendment-index: uint }
  {
    amendment-text: (string-utf8 500),
    proposer: principal,
    created-at: uint,
    votes-for: uint,
    votes-against: uint
  }
)

;; Helper Functions

;; Check if caller is contract admin
(define-private (is-contract-admin)
  (is-eq tx-sender (var-get contract-admin))
)

;; Check if governance is not paused
(define-private (is-governance-active)
  (not (var-get governance-paused))
)

;; Get stakeholder voting weight based on type and reputation
(define-private (calculate-voting-weight (stakeholder-type (string-ascii 30)) (reputation uint))
  (if (is-eq stakeholder-type STAKEHOLDER-OFFICIAL)
    (+ u3 (/ reputation u100))
    (if (is-eq stakeholder-type STAKEHOLDER-EXPERT)
      (+ u2 (/ reputation u200))
      (if (is-eq stakeholder-type STAKEHOLDER-ORGANIZATION)
        (+ u2 (/ reputation u150))
        (+ u1 (/ reputation u300)) ;; Citizens
      )
    )
  )
)

;; Check if proposal voting period is active
(define-private (is-voting-period-active (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (and
        (is-eq (get status proposal-info) STATUS-VOTING)
        (< burn-block-height (get voting-deadline proposal-info))
      )
    false
  )
)

;; Calculate quorum for a proposal
(define-private (calculate-quorum (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (let
        (
          (total-eligible-voters (var-get total-stakeholders))
          (quorum-percentage (var-get quorum-threshold))
        )
        (/ (* total-eligible-voters quorum-percentage) u100)
      )
    u0
  )
)

;; Get next proposal ID
(define-private (get-next-proposal-id)
  (begin
    (var-set proposal-counter (+ (var-get proposal-counter) u1))
    (var-get proposal-counter)
  )
)

;; Public Functions

;; Register as a stakeholder
(define-public (register-stakeholder (stakeholder-type (string-ascii 30)))
  (let
    (
      (stakeholder tx-sender)
    )
    ;; Check if governance is active
    (asserts! (is-governance-active) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Check if already registered
    (asserts! (is-none (map-get? stakeholders { stakeholder: stakeholder }))
              ERR-ALREADY-VOTED) ;; Reusing error for "already registered"
    
    ;; Validate stakeholder type
    (asserts! (or
                (is-eq stakeholder-type STAKEHOLDER-CITIZEN)
                (is-eq stakeholder-type STAKEHOLDER-EXPERT)
                (is-eq stakeholder-type STAKEHOLDER-OFFICIAL)
                (is-eq stakeholder-type STAKEHOLDER-ORGANIZATION)
              )
              ERR-INVALID-STAKEHOLDER-TYPE)
    
    ;; Register stakeholder
    (map-set stakeholders
      { stakeholder: stakeholder }
      {
        stakeholder-type: stakeholder-type,
        reputation-score: u100, ;; Starting reputation
        proposals-submitted: u0,
        votes-cast: u0,
        delegated-voting-power: u0,
        registered-at: burn-block-height,
        active-status: true,
        voting-weight: (calculate-voting-weight stakeholder-type u100)
      }
    )
    
    ;; Update total stakeholders
    (var-set total-stakeholders (+ (var-get total-stakeholders) u1))
    
    (ok stakeholder)
  )
)

;; Submit a new legal reform proposal
(define-public (submit-proposal
    (title (string-ascii 200))
    (description (string-utf8 1000))
    (category (string-ascii 50))
    (voting-period uint)
  )
  (let
    (
      (proposer tx-sender)
      (proposal-id (get-next-proposal-id))
      (voting-deadline (+ burn-block-height voting-period))
    )
    ;; Check if governance is active
    (asserts! (is-governance-active) ERR-UNAUTHORIZED-ACCESS)
    
    ;; Check if proposer is registered stakeholder
    (asserts! (is-some (map-get? stakeholders { stakeholder: proposer }))
              ERR-UNAUTHORIZED-ACCESS)
    
    ;; Validate voting period
    (asserts! (>= voting-period (var-get minimum-voting-period))
              ERR-INVALID-VOTING-DEADLINE)
    
    ;; Create proposal
    (map-set legal-proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        category: category,
        proposer: proposer,
        created-at: burn-block-height,
        voting-deadline: voting-deadline,
        status: STATUS-DRAFT,
        votes-for: u0,
        votes-against: u0,
        total-participants: u0,
        implementation-date: u0,
        impact-score: u0,
        required-quorum: (calculate-quorum proposal-id)
      }
    )
    
    ;; Update proposer's submission count
    (match (map-get? stakeholders { stakeholder: proposer })
      stakeholder-info
        (map-set stakeholders
          { stakeholder: proposer }
          (merge stakeholder-info {
            proposals-submitted: (+ (get proposals-submitted stakeholder-info) u1)
          })
        )
      false
    )
    
    (ok proposal-id)
  )
)

;; Update proposal status (admin or proposer only)
(define-public (update-proposal-status
    (proposal-id uint)
    (new-status (string-ascii 20))
  )
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (begin
        ;; Check authorization (admin or original proposer)
        (asserts! (or
                   (is-contract-admin)
                   (is-eq tx-sender (get proposer proposal-info))
                 )
                 ERR-UNAUTHORIZED-ACCESS)
        
        ;; Validate status transition
        (asserts! (or
                   (is-eq new-status STATUS-DRAFT)
                   (is-eq new-status STATUS-REVIEW)
                   (is-eq new-status STATUS-VOTING)
                   (is-eq new-status STATUS-WITHDRAWN)
                 )
                 ERR-INVALID-PROPOSAL-STATUS)
        
        ;; Update proposal status
        (map-set legal-proposals
          { proposal-id: proposal-id }
          (merge proposal-info { status: new-status })
        )
        
        (ok proposal-id)
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Cast vote on a proposal
(define-public (cast-vote
    (proposal-id uint)
    (vote bool)
    (reasoning (string-utf8 500))
  )
  (let
    (
      (voter tx-sender)
    )
    ;; Check if proposal exists and voting is active
    (asserts! (is-voting-period-active proposal-id) ERR-VOTING-PERIOD-EXPIRED)
    
    ;; Check if voter is registered
    (match (map-get? stakeholders { stakeholder: voter })
      voter-info
        (begin
          ;; Check if already voted
          (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: voter }))
                   ERR-ALREADY-VOTED)
          
          ;; Record vote
          (map-set proposal-votes
            { proposal-id: proposal-id, voter: voter }
            {
              vote: vote,
              voting-power: (get voting-weight voter-info),
              cast-at: burn-block-height,
              reasoning: reasoning
            }
          )
          
          ;; Update proposal vote counts
          (match (map-get? legal-proposals { proposal-id: proposal-id })
            proposal-info
              (let
                (
                  (new-votes-for (if vote 
                                   (+ (get votes-for proposal-info) (get voting-weight voter-info))
                                   (get votes-for proposal-info)))
                  (new-votes-against (if (not vote)
                                       (+ (get votes-against proposal-info) (get voting-weight voter-info))
                                       (get votes-against proposal-info)))
                )
                (map-set legal-proposals
                  { proposal-id: proposal-id }
                  (merge proposal-info {
                    votes-for: new-votes-for,
                    votes-against: new-votes-against,
                    total-participants: (+ (get total-participants proposal-info) u1)
                  })
                )
              )
            false
          )
          
          ;; Update voter's cast count
          (map-set stakeholders
            { stakeholder: voter }
            (merge voter-info {
              votes-cast: (+ (get votes-cast voter-info) u1),
              reputation-score: (+ (get reputation-score voter-info) u5) ;; Small reputation boost
            })
          )
          
          (ok proposal-id)
        )
      ERR-UNAUTHORIZED-ACCESS
    )
  )
)

;; Delegate voting power to another stakeholder
(define-public (delegate-voting-power
    (delegate principal)
    (delegation-weight uint)
  )
  (let
    (
      (delegator tx-sender)
    )
    ;; Check if both parties are registered stakeholders
    (asserts! (is-some (map-get? stakeholders { stakeholder: delegator }))
              ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-some (map-get? stakeholders { stakeholder: delegate }))
              ERR-UNAUTHORIZED-ACCESS)
    
    ;; Check delegation weight is valid
    (asserts! (and (> delegation-weight u0) (<= delegation-weight u100))
              ERR-DELEGATION-FAILED)
    
    ;; Create delegation
    (map-set voting-delegations
      { delegator: delegator }
      {
        delegate: delegate,
        delegation-weight: delegation-weight,
        created-at: burn-block-height,
        active: true
      }
    )
    
    ;; Update delegate's delegated voting power
    (match (map-get? stakeholders { stakeholder: delegate })
      delegate-info
        (map-set stakeholders
          { stakeholder: delegate }
          (merge delegate-info {
            delegated-voting-power: (+ (get delegated-voting-power delegate-info) delegation-weight)
          })
        )
      false
    )
    
    (ok delegate)
  )
)

;; Execute approved proposal
(define-public (execute-approved-proposal (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (begin
        ;; Check if proposal is approved and not already executed
        (asserts! (is-eq (get status proposal-info) STATUS-APPROVED)
                 ERR-INVALID-PROPOSAL-STATUS)
        
        ;; Check if quorum was met and majority voted for
        (asserts! (>= (get total-participants proposal-info) (get required-quorum proposal-info))
                 ERR-QUORUM-NOT-MET)
        (asserts! (> (get votes-for proposal-info) (get votes-against proposal-info))
                 ERR-PROPOSAL-ALREADY-EXECUTED) ;; Reusing error for "not majority"
        
        ;; Update proposal to executed status
        (map-set legal-proposals
          { proposal-id: proposal-id }
          (merge proposal-info {
            status: STATUS-EXECUTED,
            implementation-date: burn-block-height
          })
        )
        
        ;; Boost reputation of proposer
        (match (map-get? stakeholders { stakeholder: (get proposer proposal-info) })
          proposer-info
            (map-set stakeholders
              { stakeholder: (get proposer proposal-info) }
              (merge proposer-info {
                reputation-score: (+ (get reputation-score proposer-info) u50)
              })
            )
          false
        )
        
        (ok proposal-id)
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Withdraw proposal (proposer only)
(define-public (withdraw-proposal (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (begin
        ;; Check if caller is proposer
        (asserts! (is-eq tx-sender (get proposer proposal-info))
                 ERR-UNAUTHORIZED-ACCESS)
        
        ;; Check if proposal can be withdrawn
        (asserts! (or
                   (is-eq (get status proposal-info) STATUS-DRAFT)
                   (is-eq (get status proposal-info) STATUS-REVIEW)
                 )
                 ERR-INVALID-PROPOSAL-STATUS)
        
        ;; Update status to withdrawn
        (map-set legal-proposals
          { proposal-id: proposal-id }
          (merge proposal-info { status: STATUS-WITHDRAWN })
        )
        
        (ok proposal-id)
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Read-only Functions

;; Get proposal details
(define-read-only (get-proposal-details (proposal-id uint))
  (map-get? legal-proposals { proposal-id: proposal-id })
)

;; Get voting results
(define-read-only (get-voting-results (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (ok {
        votes-for: (get votes-for proposal-info),
        votes-against: (get votes-against proposal-info),
        total-participants: (get total-participants proposal-info),
        required-quorum: (get required-quorum proposal-info),
        quorum-met: (>= (get total-participants proposal-info) (get required-quorum proposal-info))
      })
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Get stakeholder profile
(define-read-only (get-stakeholder-profile (stakeholder principal))
  (map-get? stakeholders { stakeholder: stakeholder })
)

;; Get individual vote details
(define-read-only (get-vote-details (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Calculate proposal impact score
(define-read-only (calculate-proposal-impact (proposal-id uint))
  (match (map-get? legal-proposals { proposal-id: proposal-id })
    proposal-info
      (let
        (
          (participation-score (* (get total-participants proposal-info) u10))
          (majority-score (if (> (get votes-for proposal-info) (get votes-against proposal-info)) u50 u0))
          (category-weight u1) ;; Could be expanded based on category
        )
        (ok (+ participation-score majority-score (* category-weight u20)))
      )
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Get delegation details
(define-read-only (get-delegation-details (delegator principal))
  (map-get? voting-delegations { delegator: delegator })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-proposals: (var-get proposal-counter),
    total-stakeholders: (var-get total-stakeholders),
    governance-paused: (var-get governance-paused),
    minimum-voting-period: (var-get minimum-voting-period),
    quorum-threshold: (var-get quorum-threshold)
  }
)

;; Administrative Functions

;; Pause governance (admin only)
(define-public (pause-governance)
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (var-set governance-paused true)
    (ok true)
  )
)

;; Unpause governance (admin only)
(define-public (unpause-governance)
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (var-set governance-paused false)
    (ok true)
  )
)

;; Update minimum voting period (admin only)
(define-public (update-minimum-voting-period (new-period uint))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (> new-period u0) ERR-INVALID-VOTING-DEADLINE)
    (var-set minimum-voting-period new-period)
    (ok new-period)
  )
)

;; Transfer admin privileges (admin only)
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-ACCESS)
    (var-set contract-admin new-admin)
    (ok new-admin)
  )
)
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

