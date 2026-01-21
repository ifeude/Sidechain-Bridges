;; Sidechain Consensus Contract
;; Delegated proof-of-stake consensus with checkpoint verification

(define-constant ERR-NOT-VALIDATOR (err u100))
(define-constant ERR-INSUFFICIENT-STAKE (err u101))
(define-constant ERR-ALREADY-VALIDATOR (err u102))
(define-constant ERR-INVALID-BLOCK (err u103))
(define-constant ERR-CHECKPOINT-EXISTS (err u104))

(define-map validators
  principal
  {
    stake: uint,
    active: bool,
    blocks-produced: uint,
    last-active: uint,
    slashed: bool
  }
)

(define-map checkpoints
  { block-number: uint }
  {
    state-root: (buff 32),
    submitter: principal,
    timestamp: uint,
    confirmed: bool
  }
)

(define-data-var min-validator-stake uint u10000)
(define-data-var active-validators uint u0)
(define-data-var total-stake uint u0)
(define-data-var latest-checkpoint uint u0)

(define-read-only (get-validator (validator principal))
  (map-get? validators validator)
)

(define-read-only (get-checkpoint (block-number uint))
  (map-get? checkpoints { block-number: block-number })
)

(define-read-only (is-active-validator (validator principal))
  (match (get-validator validator)
    validator-data (and
      (get active validator-data)
      (not (get slashed validator-data))
      (>= (get stake validator-data) (var-get min-validator-stake))
    )
    false
  )
)

(define-public (register-validator (stake uint))
  (begin
    (asserts! (>= stake (var-get min-validator-stake)) ERR-INSUFFICIENT-STAKE)
    (asserts! (is-none (get-validator tx-sender)) ERR-ALREADY-VALIDATOR)
    
    (map-set validators
      tx-sender
      {
        stake: stake,
        active: true,
        blocks-produced: u0,
        last-active: stacks-block-height,
        slashed: false
      }
    )
    
    (var-set active-validators (+ (var-get active-validators) u1))
    (var-set total-stake (+ (var-get total-stake) stake))
    (ok true)
  )
)

(define-public (submit-checkpoint
  (block-number uint)
  (state-root (buff 32)))
  (begin
    (asserts! (is-active-validator tx-sender) ERR-NOT-VALIDATOR)
    (asserts! (is-none (get-checkpoint block-number)) ERR-CHECKPOINT-EXISTS)
    
    (map-set checkpoints
      { block-number: block-number }
      {
        state-root: state-root,
        submitter: tx-sender,
        timestamp: stacks-block-height,
        confirmed: false
      }
    )
    
    (var-set latest-checkpoint block-number)
    (ok true)
  )
)

(define-public (confirm-checkpoint (block-number uint))
  (let
    (
      (checkpoint (unwrap! (get-checkpoint block-number) ERR-INVALID-BLOCK))
    )
    (asserts! (is-active-validator tx-sender) ERR-NOT-VALIDATOR)
    
    (map-set checkpoints
      { block-number: block-number }
      (merge checkpoint { confirmed: true })
    )
    
    (ok true)
  )
)

(define-public (slash-validator (validator principal))
  (let
    (
      (validator-data (unwrap! (get-validator validator) ERR-NOT-VALIDATOR))
    )
    (asserts! (is-active-validator tx-sender) ERR-NOT-VALIDATOR)
    
    (map-set validators
      validator
      (merge validator-data {
        slashed: true,
        active: false
      })
    )
    
    (var-set active-validators (- (var-get active-validators) u1))
    (var-set total-stake (- (var-get total-stake) (get stake validator-data)))
    (ok true)
  )
)

(define-public (increase-stake (amount uint))
  (let
    (
      (validator-data (unwrap! (get-validator tx-sender) ERR-NOT-VALIDATOR))
    )
    (map-set validators
      tx-sender
      (merge validator-data {
        stake: (+ (get stake validator-data) amount)
      })
    )
    
    (var-set total-stake (+ (var-get total-stake) amount))
    (ok true)
  )
)