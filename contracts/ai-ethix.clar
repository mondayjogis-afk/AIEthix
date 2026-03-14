;; AIEthix - On-Chain AI Ethics DAO (Transparency in algorithm decisions)
;; One-contract, no traits, no cross-contract calls. Clean Clarity.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Constants and error codes
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-MEMBER u100)
(define-constant ERR-PROPOSAL-NOT-FOUND u101)
(define-constant ERR-ALREADY-VOTED u102)
(define-constant ERR-VOTING-CLOSED u103)
(define-constant ERR-EXECUTED u104)
(define-constant ERR-NO-ACTION u105)
(define-constant ERR-DECISION-EXISTS u106)
(define-constant ERR-DECISION-NOT-FOUND u107)
(define-constant ERR-ALREADY-MEMBER u109)
(define-constant ERR-NOT-PENDING u110)

(define-constant ACTION-APPROVE-DECISION u1)
(define-constant ACTION-SET-POLICY u2)

(define-constant VOTING-PERIOD u720)
;; ~720 blocks ~ 1 day on Stacks mainnet; adjust per environment as desired.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Data Vars and Maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Any principal can become a member by registering.
(define-data-var member-count uint u0)
(define-map members principal uint)                ;; principal -> block-height joined

;; AI decision registry
(define-data-var last-decision-id uint u0)
(define-map decisions uint                         ;; id -> record
  {
    submitter: principal,
    model-id: (string-ascii 80),
    input-hash: (buff 32),
    output-hash: (buff 32),
    rationale-hash: (buff 32),
    timestamp: uint,
    approved: bool,
    pending: bool
  }
)

;; Proposals and votes
(define-data-var last-proposal-id uint u0)
(define-map proposals uint
  {
    proposer: principal,
    title: (string-ascii 80),
    details-hash: (buff 32),
    action: uint,                         ;; u1 approve-decision, u2 set-policy
    decision-id: uint,                    ;; used when action = u1
    policy-key: (string-ascii 32),        ;; used when action = u2
    policy-value: (string-ascii 200),     ;; used when action = u2
    created-at: uint,
    deadline: uint,
    yes: uint,
    no: uint,
    executed: bool
  }
)

(define-map votes { proposal-id: uint, voter: principal } bool)

;; Policy store: free-form key/value pairs governed by proposals
(define-map policies (string-ascii 32) (string-ascii 200))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (is-member (who principal))
  (is-some (map-get? members who))
)

(define-private (assert-member (who principal))
  (if (is-some (map-get? members who))
      (ok true)
      (err ERR-NOT-MEMBER)
  )
)


(define-read-only (proposal-open? (pid uint))
  (match (map-get? proposals pid)
    proposal (not (get executed proposal))
    false
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Membership
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-member)
  (begin
    (if (is-some (map-get? members tx-sender))
        (err ERR-ALREADY-MEMBER)
        (begin
          (map-set members tx-sender u0)
          (var-set member-count (+ (var-get member-count) u1))
          (ok true)
        )
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Decision submission (transparency records)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (submit-decision
  (model-id (string-ascii 80))
  (input-hash (buff 32))
  (output-hash (buff 32))
  (rationale-hash (buff 32)))
  (begin
    (try! (assert-member tx-sender))
    (let
      (
        (new-id (+ (var-get last-decision-id) u1))
      )
      (var-set last-decision-id new-id)
      (map-set decisions new-id
        {
          submitter: tx-sender,
          model-id: model-id,
          input-hash: input-hash,
          output-hash: output-hash,
          rationale-hash: rationale-hash,
          timestamp: u0,
          approved: false,
          pending: true
        }
      )
      (ok new-id)
    )
  )
)

(define-read-only (get-decision (id uint))
  (map-get? decisions id)
)

(define-read-only (decision-count)
  (var-get last-decision-id)
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Proposals
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (new-proposal-base
  (title (string-ascii 80))
  (details-hash (buff 32))
  (action uint)
  (decision-id uint)
  (policy-key (string-ascii 32))
  (policy-value (string-ascii 200)))
  (let
    (
      (pid (+ (var-get last-proposal-id) u1))
    )
    (begin
      (var-set last-proposal-id pid)
      (map-set proposals pid
        {
          proposer: tx-sender,
          title: title,
          details-hash: details-hash,
          action: action,
          decision-id: decision-id,
          policy-key: policy-key,
          policy-value: policy-value,
          created-at: u0,
          deadline: u0,
          yes: u0,
          no: u0,
          executed: false
        }
      )
      (ok pid)
    )
  )
)

(define-public (propose-approve-decision
  (decision-id uint)
  (title (string-ascii 80))
  (details-hash (buff 32)))
  (begin
    (try! (assert-member tx-sender))
    (if (is-some (map-get? decisions decision-id))
        (new-proposal-base title details-hash ACTION-APPROVE-DECISION decision-id "" "")
        (err ERR-DECISION-NOT-FOUND)
    )
  )
)

(define-public (propose-set-policy
  (key (string-ascii 32))
  (value (string-ascii 200))
  (title (string-ascii 80))
  (details-hash (buff 32)))
  (begin
    (try! (assert-member tx-sender))
    (new-proposal-base title details-hash ACTION-SET-POLICY u0 key value)
  )
)

(define-read-only (get-proposal (pid uint))
  (map-get? proposals pid)
)

(define-read-only (proposal-count)
  (var-get last-proposal-id)
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Voting
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (vote (pid uint) (support bool))
  (begin
    (try! (assert-member tx-sender))
    (match (map-get? proposals pid)
      proposal
        (let
          (
            (ex (get executed proposal))
          )
          (if ex
              (err ERR-EXECUTED)
              (if (is-some (map-get? votes { proposal-id: pid, voter: tx-sender }))
                  (err ERR-ALREADY-VOTED)
                  (begin
                    (map-set votes { proposal-id: pid, voter: tx-sender } support)
                    (if support
                        (map-set proposals pid (merge proposal { yes: (+ (get yes proposal) u1) }))
                        (map-set proposals pid (merge proposal { no: (+ (get no proposal) u1) }))
                    )
                    (ok true)
                  )
              )
          )
        )
      (err ERR-PROPOSAL-NOT-FOUND)
    )
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Execution
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (apply-approve-decision (proposal { proposer: principal, title: (string-ascii 80), details-hash: (buff 32), action: uint, decision-id: uint, policy-key: (string-ascii 32), policy-value: (string-ascii 200), created-at: uint, deadline: uint, yes: uint, no: uint, executed: bool }))
  (match (map-get? decisions (get decision-id proposal))
    drec
      (if (get pending drec)
          (begin
            (map-set decisions (get decision-id proposal) (merge drec { approved: true, pending: false }))
            (ok true)
          )
          (err ERR-NOT-PENDING)
      )
    (err ERR-DECISION-NOT-FOUND)
  )
)

(define-private (apply-set-policy (proposal { proposer: principal, title: (string-ascii 80), details-hash: (buff 32), action: uint, decision-id: uint, policy-key: (string-ascii 32), policy-value: (string-ascii 200), created-at: uint, deadline: uint, yes: uint, no: uint, executed: bool }))
  (begin
    (map-set policies (get policy-key proposal) (get policy-value proposal))
    (ok true)
  )
)

(define-public (execute (pid uint))
  (match (map-get? proposals pid)
    proposal
      (let
        (
          (ex (get executed proposal))
          (y (get yes proposal))
          (n (get no proposal))
        )
        (if ex
            (err ERR-EXECUTED)
            (if (> y n)
                (let
                  (
                    (action (get action proposal))
                    (result (begin
                      (if (is-eq action ACTION-APPROVE-DECISION)
                          (apply-approve-decision proposal)
                          (if (is-eq action ACTION-SET-POLICY)
                              (apply-set-policy proposal)
                              (err ERR-NO-ACTION)
                          )
                      )
                    ))
                  )
                  (match result
                    okv
                      (begin
                        (map-set proposals pid (merge proposal { executed: true }))
                        (ok true)
                      )
                    errv (err errv)
                  )
                )
                (err ERR-NO-ACTION) ;; No action if did not pass
            )
        )
      )
    (err ERR-PROPOSAL-NOT-FOUND)
  )
)

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Policies and views
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-policy (key (string-ascii 32)))
  (map-get? policies key)
)

(define-read-only (get-member (who principal))
  (map-get? members who)
)

(define-read-only (member-total)
  (var-get member-count)
)

(define-read-only (has-voted (pid uint) (who principal))
  (is-some (map-get? votes { proposal-id: pid, voter: who }))
)

(define-read-only (tally (pid uint))
  (match (map-get? proposals pid)
    p (some { yes: (get yes p), no: (get no p), executed: (get executed p), deadline: (get deadline p) })
    none
  )
)


(define-read-only (decision-status (id uint))
  (match (map-get? decisions id)
    d (some { approved: (get approved d), pending: (get pending d), submitter: (get submitter d) })
    none
  )
)


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Example sanity helpers (no-ops useful in tests)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (version)
  u1
)

