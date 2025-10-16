;; title: law-transparency-tracker
;; version:
;; summary:
;; description:
;; LawDAO - Law Transparency Tracker
;; Tracks legal document transparency, public access, and citizen engagement

;; Constants for error handling
(define-constant ERR-DOCUMENT-NOT-FOUND (err u400))
(define-constant ERR-UNAUTHORIZED-PUBLISHER (err u401))
(define-constant ERR-INVALID-DOCUMENT-DATA (err u402))
(define-constant ERR-VERSION-CONFLICT (err u403))
(define-constant ERR-INVALID-TRANSPARENCY-SCORE (err u404))
(define-constant ERR-DOCUMENT-ALREADY-EXISTS (err u405))
(define-constant ERR-ACCESS-DENIED (err u406))
(define-constant ERR-INVALID-CATEGORY (err u407))
(define-constant ERR-FEEDBACK-TOO-LONG (err u408))
(define-constant ERR-INVALID-RATING (err u409))
(define-constant ERR-ALREADY-RATED (err u410))
(define-constant ERR-DOCUMENT-ARCHIVED (err u411))

;; Document status constants
(define-constant STATUS-ACTIVE "active")
(define-constant STATUS-ARCHIVED "archived")
(define-constant STATUS-UNDER-REVIEW "under-review")
(define-constant STATUS-PENDING "pending")
(define-constant STATUS-WITHDRAWN "withdrawn")

;; Document categories
(define-constant CATEGORY-CONSTITUTIONAL "constitutional")
(define-constant CATEGORY-CRIMINAL "criminal")
(define-constant CATEGORY-CIVIL "civil")
(define-constant CATEGORY-ADMINISTRATIVE "administrative")
(define-constant CATEGORY-REGULATORY "regulatory")
(define-constant CATEGORY-JUDICIAL "judicial")

;; Access levels
(define-constant ACCESS-PUBLIC "public")
(define-constant ACCESS-RESTRICTED "restricted")
(define-constant ACCESS-CONFIDENTIAL "confidential")

;; Contract management
(define-data-var contract-admin principal tx-sender)
(define-data-var document-counter uint u0)
(define-data-var total-access-events uint u0)
(define-data-var transparency-threshold uint u70) ;; Minimum transparency score
(define-data-var feedback-enabled bool true)

;; Data structures

;; Legal document registry
(define-map legal-documents
  { document-id: (string-ascii 100) }
  {
    title: (string-ascii 200),
    category: (string-ascii 50),
    version: uint,
    publisher: principal,
    published-at: uint,
    last-updated: uint,
    public-access-count: uint,
    restricted-access-count: uint,
    transparency-score: uint,
    status: (string-ascii 20),
    access-level: (string-ascii 20),
    document-hash: (string-ascii 64),
    file-size: uint,
    language: (string-ascii 10)
  }
)

;; Document version history
(define-map document-versions
  { document-id: (string-ascii 100), version: uint }
  {
    version-notes: (string-utf8 500),
    updated-by: principal,
    updated-at: uint,
    changes-summary: (string-utf8 300),
    previous-hash: (string-ascii 64),
    new-hash: (string-ascii 64)
  }
)

;; Public access tracking
(define-map access-logs
  { document-id: (string-ascii 100), access-index: uint }
  {
    accessor: principal,
    access-timestamp: uint,
    access-type: (string-ascii 20),
    ip-hash: (string-ascii 64),
    user-agent-hash: (string-ascii 64)
  }
)

;; Citizen feedback and ratings
(define-map citizen-feedback
  { document-id: (string-ascii 100), feedback-index: uint }
  {
    citizen: principal,
    rating: uint,
    feedback-text: (string-utf8 1000),
    submitted-at: uint,
    helpful-votes: uint,
    verified-citizen: bool
  }
)

;; Document transparency metrics
(define-map transparency-metrics
  { document-id: (string-ascii 100) }
  {
    accessibility-score: uint,
    readability-score: uint,
    engagement-score: uint,
    timeliness-score: uint,
    completeness-score: uint,
    last-calculated: uint,
    calculation-version: uint
  }
)

;; Category-specific statistics
(define-map category-stats
  { category: (string-ascii 50) }
  {
    document-count: uint,
    average-transparency: uint,
    total-access-count: uint,
    feedback-count: uint,
    last-updated: uint
  }
)

;; Publisher profiles and verification
(define-map authorized-publishers
  { publisher: principal }
  {
    organization-name: (string-ascii 100),
    verification-level: uint,
    documents-published: uint,
    average-transparency: uint,
    authorized-at: uint,
    active-status: bool,
    jurisdiction: (string-ascii 50)
  }
)

;; Helper Functions

;; Min function helper
(define-private (min-uint (a uint) (b uint))
  (if (< a b) a b)
)

;; Check if caller is contract admin
(define-private (is-contract-admin)
  (is-eq tx-sender (var-get contract-admin))
)

;; Check if publisher is authorized
(define-private (is-authorized-publisher (publisher principal))
  (match (map-get? authorized-publishers { publisher: publisher })
    publisher-info (get active-status publisher-info)
    false
  )
)

;; Validate document category
(define-private (is-valid-category (category (string-ascii 50)))
  (or
    (is-eq category CATEGORY-CONSTITUTIONAL)
    (is-eq category CATEGORY-CRIMINAL)
    (is-eq category CATEGORY-CIVIL)
    (is-eq category CATEGORY-ADMINISTRATIVE)
    (is-eq category CATEGORY-REGULATORY)
    (is-eq category CATEGORY-JUDICIAL)
  )
)

;; Calculate transparency score based on multiple factors
(define-private (calculate-transparency-score
    (document-id (string-ascii 100))
    (access-count uint)
    (feedback-count uint)
    (timeliness uint)
  )
  (let
    (
      (access-score (min-uint u30 (/ access-count u10))) ;; Max 30 points for access
      (feedback-score (min-uint u25 (* feedback-count u5))) ;; Max 25 points for feedback
      (timeliness-score (min-uint u25 (if (< timeliness u30) u25 (- u25 (/ (- timeliness u30) u10))))) ;; Max 25 points for timeliness
      (base-score u20) ;; Base 20 points for being published
    )
    (+ access-score feedback-score timeliness-score base-score)
  )
)

;; Get next access index for a document
(define-private (get-next-access-index (document-id (string-ascii 100)))
  (match (map-get? legal-documents { document-id: document-id })
    doc-info (+ (get public-access-count doc-info) (get restricted-access-count doc-info))
    u0
  )
)

;; Get next feedback index for a document
(define-private (get-next-feedback-index (document-id (string-ascii 100)))
  (fold + (map get-feedback-count (list document-id)) u0)
)

;; Helper function for feedback count (simplified)
(define-private (get-feedback-count (document-id (string-ascii 100)))
  u1 ;; Simplified - in real implementation would count feedback entries
)

;; Public Functions

;; Register as an authorized publisher
(define-public (register-publisher
    (organization-name (string-ascii 100))
    (jurisdiction (string-ascii 50))
  )
  (let
    (
      (publisher tx-sender)
    )
    ;; Check if already registered
    (asserts! (is-none (map-get? authorized-publishers { publisher: publisher }))
              ERR-DOCUMENT-ALREADY-EXISTS)
    
    ;; Validate input
    (asserts! (> (len organization-name) u0) ERR-INVALID-DOCUMENT-DATA)
    (asserts! (> (len jurisdiction) u0) ERR-INVALID-DOCUMENT-DATA)
    
    ;; Register publisher (requires admin approval)
    (map-set authorized-publishers
      { publisher: publisher }
      {
        organization-name: organization-name,
        verification-level: u1, ;; Basic level
        documents-published: u0,
        average-transparency: u0,
        authorized-at: burn-block-height,
        active-status: false, ;; Requires admin activation
        jurisdiction: jurisdiction
      }
    )
    
    (ok publisher)
  )
)

;; Authorize a publisher (admin only)
(define-public (authorize-publisher (publisher principal))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-PUBLISHER)
    
    (match (map-get? authorized-publishers { publisher: publisher })
      publisher-info
        (begin
          (map-set authorized-publishers
            { publisher: publisher }
            (merge publisher-info { active-status: true })
          )
          (ok publisher)
        )
      ERR-DOCUMENT-NOT-FOUND
    )
  )
)

;; Register a new legal document
(define-public (register-document
    (document-id (string-ascii 100))
    (title (string-ascii 200))
    (category (string-ascii 50))
    (document-hash (string-ascii 64))
    (file-size uint)
    (access-level (string-ascii 20))
  )
  (let
    (
      (publisher tx-sender)
    )
    ;; Check if publisher is authorized
    (asserts! (is-authorized-publisher publisher) ERR-UNAUTHORIZED-PUBLISHER)
    
    ;; Check if document already exists
    (asserts! (is-none (map-get? legal-documents { document-id: document-id }))
              ERR-DOCUMENT-ALREADY-EXISTS)
    
    ;; Validate inputs
    (asserts! (is-valid-category category) ERR-INVALID-CATEGORY)
    (asserts! (> (len title) u0) ERR-INVALID-DOCUMENT-DATA)
    (asserts! (> file-size u0) ERR-INVALID-DOCUMENT-DATA)
    
    ;; Register document
    (map-set legal-documents
      { document-id: document-id }
      {
        title: title,
        category: category,
        version: u1,
        publisher: publisher,
        published-at: burn-block-height,
        last-updated: burn-block-height,
        public-access-count: u0,
        restricted-access-count: u0,
        transparency-score: u50, ;; Initial score
        status: STATUS-ACTIVE,
        access-level: access-level,
        document-hash: document-hash,
        file-size: file-size,
        language: "en" ;; Default to English
      }
    )
    
    ;; Initialize transparency metrics
    (map-set transparency-metrics
      { document-id: document-id }
      {
        accessibility-score: u20,
        readability-score: u20,
        engagement-score: u0,
        timeliness-score: u25,
        completeness-score: u20,
        last-calculated: burn-block-height,
        calculation-version: u1
      }
    )
    
    ;; Update category statistics
    (match (map-get? category-stats { category: category })
      category-info
        (map-set category-stats
          { category: category }
          (merge category-info {
            document-count: (+ (get document-count category-info) u1),
            last-updated: burn-block-height
          })
        )
      (map-set category-stats
        { category: category }
        {
          document-count: u1,
          average-transparency: u50,
          total-access-count: u0,
          feedback-count: u0,
          last-updated: burn-block-height
        }
      )
    )
    
    ;; Update publisher statistics
    (match (map-get? authorized-publishers { publisher: publisher })
      publisher-info
        (map-set authorized-publishers
          { publisher: publisher }
          (merge publisher-info {
            documents-published: (+ (get documents-published publisher-info) u1)
          })
        )
      false
    )
    
    ;; Update document counter
    (var-set document-counter (+ (var-get document-counter) u1))
    
    (ok document-id)
  )
)

;; Update document version
(define-public (update-document-version
    (document-id (string-ascii 100))
    (version-notes (string-utf8 500))
    (changes-summary (string-utf8 300))
    (new-hash (string-ascii 64))
  )
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (begin
        ;; Check if caller is original publisher or admin
        (asserts! (or
                   (is-eq tx-sender (get publisher document-info))
                   (is-contract-admin)
                 )
                 ERR-UNAUTHORIZED-PUBLISHER)
        
        ;; Check if document is not archived
        (asserts! (not (is-eq (get status document-info) STATUS-ARCHIVED))
                 ERR-DOCUMENT-ARCHIVED)
        
        (let
          (
            (new-version (+ (get version document-info) u1))
          )
          ;; Record version history
          (map-set document-versions
            { document-id: document-id, version: new-version }
            {
              version-notes: version-notes,
              updated-by: tx-sender,
              updated-at: burn-block-height,
              changes-summary: changes-summary,
              previous-hash: (get document-hash document-info),
              new-hash: new-hash
            }
          )
          
          ;; Update document with new version
          (map-set legal-documents
            { document-id: document-id }
            (merge document-info {
              version: new-version,
              last-updated: burn-block-height,
              document-hash: new-hash
            })
          )
          
          (ok new-version)
        )
      )
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Record public access to document
(define-public (record-public-access
    (document-id (string-ascii 100))
    (access-type (string-ascii 20))
  )
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (begin
        ;; Check if document is publicly accessible
        (asserts! (or
                   (is-eq (get access-level document-info) ACCESS-PUBLIC)
                   (is-contract-admin)
                 )
                 ERR-ACCESS-DENIED)
        
        (let
          (
            (access-index (get-next-access-index document-id))
          )
          ;; Log access
          (map-set access-logs
            { document-id: document-id, access-index: access-index }
            {
              accessor: tx-sender,
              access-timestamp: burn-block-height,
              access-type: access-type,
              ip-hash: "0000000000000000000000000000000000000000000000000000000000000000", ;; Placeholder
              user-agent-hash: "0000000000000000000000000000000000000000000000000000000000000000" ;; Placeholder
            }
          )
          
          ;; Update access count
          (map-set legal-documents
            { document-id: document-id }
            (merge document-info {
              public-access-count: (+ (get public-access-count document-info) u1)
            })
          )
          
          ;; Update total access events
          (var-set total-access-events (+ (var-get total-access-events) u1))
          
          (ok access-index)
        )
      )
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Submit citizen feedback
(define-public (submit-citizen-feedback
    (document-id (string-ascii 100))
    (rating uint)
    (feedback-text (string-utf8 1000))
  )
  (let
    (
      (citizen tx-sender)
      (feedback-index (get-next-feedback-index document-id))
    )
    ;; Check if feedback is enabled
    (asserts! (var-get feedback-enabled) ERR-ACCESS-DENIED)
    
    ;; Validate rating (1-5)
    (asserts! (and (>= rating u1) (<= rating u5)) ERR-INVALID-RATING)
    
    ;; Check if document exists
    (asserts! (is-some (map-get? legal-documents { document-id: document-id }))
              ERR-DOCUMENT-NOT-FOUND)
    
    ;; Record feedback
    (map-set citizen-feedback
      { document-id: document-id, feedback-index: feedback-index }
      {
        citizen: citizen,
        rating: rating,
        feedback-text: feedback-text,
        submitted-at: burn-block-height,
        helpful-votes: u0,
        verified-citizen: false ;; Could be enhanced with verification system
      }
    )
    
    (ok feedback-index)
  )
)

;; Update transparency score (admin or automated)
(define-public (update-transparency-score (document-id (string-ascii 100)))
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (let
        (
          (age-in-blocks (- burn-block-height (get published-at document-info)))
          (new-score (calculate-transparency-score 
                      document-id 
                      (get public-access-count document-info)
                      u0 ;; Simplified feedback count
                      age-in-blocks))
        )
        ;; Update document transparency score
        (map-set legal-documents
          { document-id: document-id }
          (merge document-info { transparency-score: new-score })
        )
        
        ;; Update transparency metrics
        (match (map-get? transparency-metrics { document-id: document-id })
          metrics
            (map-set transparency-metrics
              { document-id: document-id }
              (merge metrics {
                last-calculated: burn-block-height,
                calculation-version: (+ (get calculation-version metrics) u1)
              })
            )
          false
        )
        
        (ok new-score)
      )
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Read-only Functions

;; Get document details
(define-read-only (get-document-details (document-id (string-ascii 100)))
  (map-get? legal-documents { document-id: document-id })
)

;; Get transparency metrics
(define-read-only (get-transparency-metrics (document-id (string-ascii 100)))
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (match (map-get? transparency-metrics { document-id: document-id })
        metrics
          (ok {
            document-score: (get transparency-score document-info),
            accessibility-score: (get accessibility-score metrics),
            readability-score: (get readability-score metrics),
            engagement-score: (get engagement-score metrics),
            timeliness-score: (get timeliness-score metrics),
            completeness-score: (get completeness-score metrics),
            last-calculated: (get last-calculated metrics)
          })
        ERR-DOCUMENT-NOT-FOUND
      )
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Get access statistics
(define-read-only (get-access-statistics (document-id (string-ascii 100)))
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (ok {
        public-access-count: (get public-access-count document-info),
        restricted-access-count: (get restricted-access-count document-info),
        total-access-count: (+ (get public-access-count document-info) (get restricted-access-count document-info)),
        last-accessed: burn-block-height ;; Simplified
      })
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Get document version history
(define-read-only (get-document-version-history (document-id (string-ascii 100)) (version uint))
  (map-get? document-versions { document-id: document-id, version: version })
)

;; Get category statistics
(define-read-only (get-category-statistics (category (string-ascii 50)))
  (map-get? category-stats { category: category })
)

;; Get publisher profile
(define-read-only (get-publisher-profile (publisher principal))
  (map-get? authorized-publishers { publisher: publisher })
)

;; Calculate document transparency score (read-only)
(define-read-only (calculate-document-transparency-score (document-id (string-ascii 100)))
  (match (map-get? legal-documents { document-id: document-id })
    document-info
      (let
        (
          (age-in-blocks (- burn-block-height (get published-at document-info)))
        )
        (ok (calculate-transparency-score 
             document-id 
             (get public-access-count document-info)
             u0 ;; Simplified feedback count
             age-in-blocks))
      )
    ERR-DOCUMENT-NOT-FOUND
  )
)

;; Get system overview
(define-read-only (get-system-overview)
  {
    total-documents: (var-get document-counter),
    total-access-events: (var-get total-access-events),
    transparency-threshold: (var-get transparency-threshold),
    feedback-enabled: (var-get feedback-enabled)
  }
)

;; Administrative Functions

;; Archive document (admin only)
(define-public (archive-document (document-id (string-ascii 100)))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-PUBLISHER)
    
    (match (map-get? legal-documents { document-id: document-id })
      document-info
        (begin
          (map-set legal-documents
            { document-id: document-id }
            (merge document-info { status: STATUS-ARCHIVED })
          )
          (ok document-id)
        )
      ERR-DOCUMENT-NOT-FOUND
    )
  )
)

;; Toggle feedback system (admin only)
(define-public (toggle-feedback-system)
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-PUBLISHER)
    (var-set feedback-enabled (not (var-get feedback-enabled)))
    (ok (var-get feedback-enabled))
  )
)

;; Transfer admin privileges (admin only)
(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-contract-admin) ERR-UNAUTHORIZED-PUBLISHER)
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

