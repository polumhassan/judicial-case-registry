;; Judicial Case Registry Smart Contract
;; A blockchain-based system for maintaining immutable judicial case records

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-case-closed (err u105))
(define-constant err-invalid-role (err u106))
(define-constant err-invalid-input (err u107))
(define-constant err-evidence-not-found (err u108))
(define-constant err-cannot-modify (err u109))

;; Case status constants
(define-constant status-filed u1)
(define-constant status-under-review u2)
(define-constant status-hearing-scheduled u3)
(define-constant status-in-trial u4)
(define-constant status-verdict-pending u5)
(define-constant status-closed u6)
(define-constant status-appealed u7)

;; Role constants
(define-constant role-admin u1)
(define-constant role-judge u2)
(define-constant role-clerk u3)
(define-constant role-legal-rep u4)
(define-constant role-observer u5)

;; Data Variables
(define-data-var case-counter uint u0)
(define-data-var evidence-counter uint u0)
(define-data-var court-name (string-ascii 100) "Supreme Court")
(define-data-var contract-active bool true)

;; Data Maps

;; User roles mapping
(define-map user-roles
  principal
  {
    role: uint,
    assigned-by: principal,
    assigned-at: uint,
    active: bool
  }
)

;; Case records mapping
(define-map cases
  uint
  {
    case-number: (string-ascii 50),
    filing-timestamp: uint,
    filing-block: uint,
    court-jurisdiction: (string-ascii 100),
    case-type: (string-ascii 50),
    plaintiff: (string-ascii 100),
    defendant: (string-ascii 100),
    assigned-judge: principal,
    filed-by: principal,
    current-status: uint,
    status-updated-at: uint,
    case-description: (string-utf8 500),
    verdict: (optional (string-utf8 1000)),
    closed-at: (optional uint),
    evidence-count: uint,
    modification-count: uint
  }
)

;; Case status history
(define-map case-status-history
  { case-id: uint, status-index: uint }
  {
    status: uint,
    changed-by: principal,
    changed-at: uint,
    change-block: uint,
    notes: (string-utf8 200)
  }
)

;; Evidence records
(define-map evidence-records
  uint
  {
    case-id: uint,
    document-hash: (buff 32),
    submission-timestamp: uint,
    submission-block: uint,
    submitted-by: principal,
    evidence-type: (string-ascii 50),
    description: (string-utf8 300),
    verified: bool,
    verified-by: (optional principal),
    verified-at: (optional uint)
  }
)

;; Case evidence mapping (links cases to evidence)
(define-map case-evidence-list
  { case-id: uint, evidence-index: uint }
  uint
)

;; Case access log
(define-map case-access-log
  { case-id: uint, access-index: uint }
  {
    accessor: principal,
    access-timestamp: uint,
    access-type: (string-ascii 20)
  }
)

;; Case modification history
(define-map case-modifications
  { case-id: uint, modification-index: uint }
  {
    modified-by: principal,
    modified-at: uint,
    field-modified: (string-ascii 50),
    previous-value: (string-utf8 200),
    new-value: (string-utf8 200)
  }
)

;; Read-only functions

;; Get case details
(define-read-only (get-case (case-id uint))
  (ok (map-get? cases case-id))
)

;; Get total case count
(define-read-only (get-total-cases)
  (ok (var-get case-counter))
)

;; Get evidence details
(define-read-only (get-evidence (evidence-id uint))
  (ok (map-get? evidence-records evidence-id))
)

;; Get user role
(define-read-only (get-user-role (user principal))
  (ok (map-get? user-roles user))
)

;; Get case status history entry
(define-read-only (get-status-history (case-id uint) (status-index uint))
  (ok (map-get? case-status-history { case-id: case-id, status-index: status-index }))
)

;; Get case evidence by index
(define-read-only (get-case-evidence (case-id uint) (evidence-index uint))
  (ok (map-get? case-evidence-list { case-id: case-id, evidence-index: evidence-index }))
)

;; Get case modification history
(define-read-only (get-case-modification (case-id uint) (modification-index uint))
  (ok (map-get? case-modifications { case-id: case-id, modification-index: modification-index }))
)

;; Get current case counter
(define-read-only (get-case-counter)
  (ok (var-get case-counter))
)

;; Get evidence counter
(define-read-only (get-evidence-counter)
  (ok (var-get evidence-counter))
)

;; Get court name
(define-read-only (get-court-name)
  (ok (var-get court-name))
)

;; Check if contract is active
(define-read-only (is-contract-active)
  (ok (var-get contract-active))
)

;; Check if user has minimum role
(define-read-only (has-minimum-role (user principal) (minimum-role uint))
  (match (map-get? user-roles user)
    role-data (ok (and (get active role-data) (<= (get role role-data) minimum-role)))
    (ok false)
  )
)

;; Verify document hash matches
(define-read-only (verify-evidence-hash (evidence-id uint) (document-hash (buff 32)))
  (match (map-get? evidence-records evidence-id)
    evidence-data (ok (is-eq (get document-hash evidence-data) document-hash))
    err-evidence-not-found
  )
)

;; Private functions

;; Check if caller is owner
(define-private (is-owner)
  (is-eq tx-sender contract-owner)
)

;; Check if caller is admin
(define-private (is-admin)
  (match (map-get? user-roles tx-sender)
    role-data (and (is-eq (get role role-data) role-admin) (get active role-data))
    false
  )
)

;; Check if caller is judge
(define-private (is-judge)
  (match (map-get? user-roles tx-sender)
    role-data (and (is-eq (get role role-data) role-judge) (get active role-data))
    false
  )
)

;; Check if caller is clerk
(define-private (is-clerk)
  (match (map-get? user-roles tx-sender)
    role-data (and (is-eq (get role role-data) role-clerk) (get active role-data))
    false
  )
)

;; Check if caller can modify case
(define-private (can-modify-case)
  (or (is-admin) (is-judge) (is-clerk))
)

;; Validate status transition
(define-private (is-valid-status-transition (current-status uint) (new-status uint))
  (or
    (and (is-eq current-status status-filed) (is-eq new-status status-under-review))
    (and (is-eq current-status status-under-review) (is-eq new-status status-hearing-scheduled))
    (and (is-eq current-status status-hearing-scheduled) (is-eq new-status status-in-trial))
    (and (is-eq current-status status-in-trial) (is-eq new-status status-verdict-pending))
    (and (is-eq current-status status-verdict-pending) (is-eq new-status status-closed))
    (and (is-eq current-status status-closed) (is-eq new-status status-appealed))
    (and (is-eq current-status status-appealed) (is-eq new-status status-under-review))
  )
)

;; Public functions

;; Initialize contract owner as admin
(define-public (initialize)
  (begin
    (asserts! (is-owner) err-owner-only)
    (ok (map-set user-roles contract-owner {
      role: role-admin,
      assigned-by: contract-owner,
      assigned-at: stacks-block-height,
      active: true
    }))
  )
)

;; Assign role to user
(define-public (assign-role (user principal) (new-role uint))
  (begin
    (asserts! (or (is-owner) (is-admin)) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (and (>= new-role role-admin) (<= new-role role-observer)) err-invalid-role)
    (ok (map-set user-roles user {
      role: new-role,
      assigned-by: tx-sender,
      assigned-at: stacks-block-height,
      active: true
    }))
  )
)

;; Revoke user role
(define-public (revoke-role (user principal))
  (begin
    (asserts! (or (is-owner) (is-admin)) err-unauthorized)
    (match (map-get? user-roles user)
      role-data (ok (map-set user-roles user (merge role-data { active: false })))
      err-not-found
    )
  )
)

;; Register new case
(define-public (register-case
  (case-number (string-ascii 50))
  (court-jurisdiction (string-ascii 100))
  (case-type (string-ascii 50))
  (plaintiff (string-ascii 100))
  (defendant (string-ascii 100))
  (assigned-judge principal)
  (case-description (string-utf8 500))
)
  (let
    (
      (new-case-id (+ (var-get case-counter) u1))
    )
    (asserts! (can-modify-case) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (> (len case-number) u0) err-invalid-input)
    (asserts! (> (len plaintiff) u0) err-invalid-input)
    (asserts! (> (len defendant) u0) err-invalid-input)
    
    (map-set cases new-case-id {
      case-number: case-number,
      filing-timestamp: stacks-block-height,
      filing-block: stacks-block-height,
      court-jurisdiction: court-jurisdiction,
      case-type: case-type,
      plaintiff: plaintiff,
      defendant: defendant,
      assigned-judge: assigned-judge,
      filed-by: tx-sender,
      current-status: status-filed,
      status-updated-at: stacks-block-height,
      case-description: case-description,
      verdict: none,
      closed-at: none,
      evidence-count: u0,
      modification-count: u0
    })
    
    (map-set case-status-history { case-id: new-case-id, status-index: u0 } {
      status: status-filed,
      changed-by: tx-sender,
      changed-at: stacks-block-height,
      change-block: stacks-block-height,
      notes: u"Case filed and registered"
    })
    
    (var-set case-counter new-case-id)
    (ok new-case-id)
  )
)

;; Update case status
(define-public (update-case-status (case-id uint) (new-status uint) (notes (string-utf8 200)))
  (let
    (
      (case-data (unwrap! (map-get? cases case-id) err-not-found))
      (current-status (get current-status case-data))
    )
    (asserts! (can-modify-case) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (not (is-eq current-status status-closed)) err-case-closed)
    (asserts! (is-valid-status-transition current-status new-status) err-invalid-status)
    
    (map-set cases case-id (merge case-data {
      current-status: new-status,
      status-updated-at: stacks-block-height
    }))
    
    (map-set case-status-history
      { case-id: case-id, status-index: (+ (get modification-count case-data) u1) }
      {
        status: new-status,
        changed-by: tx-sender,
        changed-at: stacks-block-height,
        change-block: stacks-block-height,
        notes: notes
      }
    )
    
    (map-set cases case-id (merge case-data {
      modification-count: (+ (get modification-count case-data) u1)
    }))
    
    (ok true)
  )
)

;; Submit evidence
(define-public (submit-evidence
  (case-id uint)
  (document-hash (buff 32))
  (evidence-type (string-ascii 50))
  (description (string-utf8 300))
)
  (let
    (
      (case-data (unwrap! (map-get? cases case-id) err-not-found))
      (new-evidence-id (+ (var-get evidence-counter) u1))
      (current-evidence-count (get evidence-count case-data))
    )
    (asserts! (can-modify-case) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (not (is-eq (get current-status case-data) status-closed)) err-case-closed)
    (asserts! (> (len evidence-type) u0) err-invalid-input)
    
    (map-set evidence-records new-evidence-id {
      case-id: case-id,
      document-hash: document-hash,
      submission-timestamp: stacks-block-height,
      submission-block: stacks-block-height,
      submitted-by: tx-sender,
      evidence-type: evidence-type,
      description: description,
      verified: false,
      verified-by: none,
      verified-at: none
    })
    
    (map-set case-evidence-list
      { case-id: case-id, evidence-index: current-evidence-count }
      new-evidence-id
    )
    
    (map-set cases case-id (merge case-data {
      evidence-count: (+ current-evidence-count u1)
    }))
    
    (var-set evidence-counter new-evidence-id)
    (ok new-evidence-id)
  )
)

;; Verify evidence
(define-public (verify-evidence (evidence-id uint))
  (let
    (
      (evidence-data (unwrap! (map-get? evidence-records evidence-id) err-evidence-not-found))
    )
    (asserts! (or (is-judge) (is-admin)) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (not (get verified evidence-data)) err-cannot-modify)
    
    (ok (map-set evidence-records evidence-id (merge evidence-data {
      verified: true,
      verified-by: (some tx-sender),
      verified-at: (some stacks-block-height)
    })))
  )
)

;; Close case with verdict
(define-public (close-case (case-id uint) (verdict-text (string-utf8 1000)))
  (let
    (
      (case-data (unwrap! (map-get? cases case-id) err-not-found))
    )
    (asserts! (or (is-judge) (is-admin)) err-unauthorized)
    (asserts! (var-get contract-active) err-cannot-modify)
    (asserts! (is-eq (get current-status case-data) status-verdict-pending) err-invalid-status)
    (asserts! (> (len verdict-text) u0) err-invalid-input)
    
    (map-set cases case-id (merge case-data {
      current-status: status-closed,
      status-updated-at: stacks-block-height,
      verdict: (some verdict-text),
      closed-at: (some stacks-block-height)
    }))
    
    (map-set case-status-history
      { case-id: case-id, status-index: (+ (get modification-count case-data) u1) }
      {
        status: status-closed,
        changed-by: tx-sender,
        changed-at: stacks-block-height,
        change-block: stacks-block-height,
        notes: u"Case closed with final verdict"
      }
    )
    
    (ok true)
  )
)

;; Set court name
(define-public (set-court-name (new-name (string-ascii 100)))
  (begin
    (asserts! (or (is-owner) (is-admin)) err-unauthorized)
    (asserts! (> (len new-name) u0) err-invalid-input)
    (var-set court-name new-name)
    (ok true)
  )
)

;; Toggle contract active status
(define-public (toggle-contract-status)
  (begin
    (asserts! (is-owner) err-owner-only)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; Log case access
(define-public (log-case-access (case-id uint) (access-type (string-ascii 20)))
  (let
    (
      (case-data (unwrap! (map-get? cases case-id) err-not-found))
      (modification-count (get modification-count case-data))
    )
    (ok (map-set case-access-log
      { case-id: case-id, access-index: modification-count }
      {
        accessor: tx-sender,
        access-timestamp: stacks-block-height,
        access-type: access-type
      }
    ))
  )
)

;; title: judicial-case-registry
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

