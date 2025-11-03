;; Dramatic Beat Extractor
;; Identifies stakes, character arcs, and turning points in email threads

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-input (err u103))
(define-constant err-unauthorized (err u104))

;; Data Variables
(define-data-var message-counter uint u0)
(define-data-var thread-counter uint u0)
(define-data-var analysis-enabled bool true)

;; Mood intensity levels
(define-constant mood-neutral u0)
(define-constant mood-low u1)
(define-constant mood-medium u2)
(define-constant mood-high u3)
(define-constant mood-critical u4)

;; Beat types
(define-constant beat-exposition u1)
(define-constant beat-rising-action u2)
(define-constant beat-climax u3)
(define-constant beat-falling-action u4)
(define-constant beat-resolution u5)

;; Data Maps
(define-map messages
  { message-id: uint }
  {
    thread-id: uint,
    sender: principal,
    content-hash: (buff 32),
    timestamp: uint,
    mood-intensity: uint,
    stakes-level: uint,
    beat-type: uint,
    is-turning-point: bool
  }
)

(define-map threads
  { thread-id: uint }
  {
    creator: principal,
    subject-hash: (buff 32),
    message-count: uint,
    total-stakes: uint,
    dramatic-arc-score: uint,
    created-at: uint,
    last-updated: uint,
    is-active: bool
  }
)

(define-map character-arcs
  { participant: principal, thread-id: uint }
  {
    message-count: uint,
    emotional-journey: (list 10 uint),
    transformation-score: uint,
    first-appearance: uint,
    last-appearance: uint
  }
)

(define-map turning-points
  { thread-id: uint, point-index: uint }
  {
    message-id: uint,
    significance: uint,
    before-mood: uint,
    after-mood: uint,
    description-hash: (buff 32)
  }
)

;; Private Functions
(define-private (calculate-stakes (mood uint) (intensity uint))
  (+ (* mood u2) intensity)
)

(define-private (determine-beat-type (position uint) (total uint))
  (let (
    (ratio (/ (* position u100) total))
  )
    (if (<= ratio u20)
      beat-exposition
      (if (<= ratio u50)
        beat-rising-action
        (if (<= ratio u70)
          beat-climax
          (if (<= ratio u90)
            beat-falling-action
            beat-resolution
          )
        )
      )
    )
  )
)

(define-private (is-turning-point-detected (prev-mood uint) (curr-mood uint))
  (>= (if (> curr-mood prev-mood) 
        (- curr-mood prev-mood) 
        (- prev-mood curr-mood)) 
      u2)
)

(define-private (calculate-arc-score (emotional-states (list 10 uint)))
  (fold + emotional-states u0)
)

;; Public Functions

;; Create a new email thread
(define-public (create-thread (subject-hash (buff 32)))
  (let (
    (new-thread-id (+ (var-get thread-counter) u1))
  )
    (asserts! (var-get analysis-enabled) err-unauthorized)
    (map-set threads
      { thread-id: new-thread-id }
      {
        creator: tx-sender,
        subject-hash: subject-hash,
        message-count: u0,
        total-stakes: u0,
        dramatic-arc-score: u0,
        created-at: stacks-block-height,
        last-updated: stacks-block-height,
        is-active: true
      }
    )
    (var-set thread-counter new-thread-id)
    (ok new-thread-id)
  )
)

;; Add a message to a thread with dramatic analysis
(define-public (add-message 
  (thread-id uint) 
  (content-hash (buff 32)) 
  (mood-intensity uint))
  (let (
    (new-message-id (+ (var-get message-counter) u1))
    (thread-data (unwrap! (map-get? threads { thread-id: thread-id }) err-not-found))
    (message-position (+ (get message-count thread-data) u1))
    (calculated-stakes (calculate-stakes mood-intensity (get total-stakes thread-data)))
    (beat-type (determine-beat-type message-position (+ message-position u5)))
  )
    (asserts! (var-get analysis-enabled) err-unauthorized)
    (asserts! (<= mood-intensity mood-critical) err-invalid-input)
    (asserts! (get is-active thread-data) err-unauthorized)
    
    ;; Store message with analysis
    (map-set messages
      { message-id: new-message-id }
      {
        thread-id: thread-id,
        sender: tx-sender,
        content-hash: content-hash,
        timestamp: stacks-block-height,
        mood-intensity: mood-intensity,
        stakes-level: calculated-stakes,
        beat-type: beat-type,
        is-turning-point: false
      }
    )
    
    ;; Update thread data
    (map-set threads
      { thread-id: thread-id }
      (merge thread-data {
        message-count: message-position,
        total-stakes: (+ (get total-stakes thread-data) calculated-stakes),
        last-updated: stacks-block-height
      })
    )
    
    ;; Update character arc
    (update-character-arc tx-sender thread-id mood-intensity)
    
    (var-set message-counter new-message-id)
    (ok new-message-id)
  )
)

;; Update character arc for a participant
(define-private (update-character-arc 
  (participant principal) 
  (thread-id uint) 
  (mood uint))
  (let (
    (existing-arc (map-get? character-arcs { participant: participant, thread-id: thread-id }))
  )
    (match existing-arc
      arc
      (let (
        (current-journey (get emotional-journey arc))
        (updated-journey (unwrap-panic (as-max-len? (append current-journey mood) u10)))
      )
        (map-set character-arcs
          { participant: participant, thread-id: thread-id }
          (merge arc {
            message-count: (+ (get message-count arc) u1),
            emotional-journey: updated-journey,
            transformation-score: (calculate-arc-score updated-journey),
            last-appearance: stacks-block-height
          })
        )
        true
      )
      ;; Create new arc
      (begin
        (map-set character-arcs
          { participant: participant, thread-id: thread-id }
          {
            message-count: u1,
            emotional-journey: (list mood),
            transformation-score: mood,
            first-appearance: stacks-block-height,
            last-appearance: stacks-block-height
          }
        )
        true
      )
    )
  )
)

;; Mark a message as a turning point
(define-public (mark-turning-point 
  (message-id uint) 
  (significance uint) 
  (description-hash (buff 32)))
  (let (
    (message-data (unwrap! (map-get? messages { message-id: message-id }) err-not-found))
    (thread-data (unwrap! (map-get? threads { thread-id: (get thread-id message-data) }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get creator thread-data)) err-owner-only)
    (asserts! (<= significance u10) err-invalid-input)
    
    ;; Update message
    (map-set messages
      { message-id: message-id }
      (merge message-data { is-turning-point: true })
    )
    
    ;; Record turning point
    (map-set turning-points
      { thread-id: (get thread-id message-data), point-index: (get message-count thread-data) }
      {
        message-id: message-id,
        significance: significance,
        before-mood: mood-neutral,
        after-mood: (get mood-intensity message-data),
        description-hash: description-hash
      }
    )
    (ok true)
  )
)

;; Calculate dramatic arc score for a thread
(define-public (calculate-dramatic-arc (thread-id uint))
  (let (
    (thread-data (unwrap! (map-get? threads { thread-id: thread-id }) err-not-found))
    (message-count (get message-count thread-data))
    (divisor (if (is-eq message-count u0) u1 message-count))
    (arc-score (/ (get total-stakes thread-data) divisor))
  )
    (map-set threads
      { thread-id: thread-id }
      (merge thread-data { dramatic-arc-score: arc-score })
    )
    (ok arc-score)
  )
)

;; Close a thread
(define-public (close-thread (thread-id uint))
  (let (
    (thread-data (unwrap! (map-get? threads { thread-id: thread-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get creator thread-data)) err-owner-only)
    (map-set threads
      { thread-id: thread-id }
      (merge thread-data { is-active: false })
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-message (message-id uint))
  (ok (map-get? messages { message-id: message-id }))
)

(define-read-only (get-thread (thread-id uint))
  (ok (map-get? threads { thread-id: thread-id }))
)

(define-read-only (get-character-arc (participant principal) (thread-id uint))
  (ok (map-get? character-arcs { participant: participant, thread-id: thread-id }))
)

(define-read-only (get-turning-point (thread-id uint) (point-index uint))
  (ok (map-get? turning-points { thread-id: thread-id, point-index: point-index }))
)

(define-read-only (get-message-counter)
  (ok (var-get message-counter))
)

(define-read-only (get-thread-counter)
  (ok (var-get thread-counter))
)

;; Admin functions
(define-public (toggle-analysis)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set analysis-enabled (not (var-get analysis-enabled)))
    (ok (var-get analysis-enabled))
  )
)

