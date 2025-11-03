;; Score and Lighting Engine
;; Applies soundtrack cues and visual tone per message mood

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-invalid-input (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-already-configured (err u204))

;; Data Variables
(define-data-var scene-counter uint u0)
(define-data-var preset-counter uint u0)
(define-data-var rendering-enabled bool true)

;; Mood types for soundtrack selection
(define-constant mood-joy u1)
(define-constant mood-sorrow u2)
(define-constant mood-tension u3)
(define-constant mood-triumph u4)
(define-constant mood-mystery u5)
(define-constant mood-neutral u0)

;; Lighting intensity levels
(define-constant lighting-dark u1)
(define-constant lighting-dim u2)
(define-constant lighting-normal u3)
(define-constant lighting-bright u4)
(define-constant lighting-dramatic u5)

;; Color grading presets
(define-constant color-warm u1)
(define-constant color-cool u2)
(define-constant color-noir u3)
(define-constant color-vibrant u4)
(define-constant color-desaturated u5)

;; Soundtrack tempo
(define-constant tempo-slow u60)
(define-constant tempo-moderate u90)
(define-constant tempo-fast u120)
(define-constant tempo-frantic u150)

;; Data Maps

(define-map scenes
  { scene-id: uint }
  {
    message-id: uint,
    owner: principal,
    mood-type: uint,
    lighting-level: uint,
    color-grading: uint,
    soundtrack-cue: uint,
    visual-effects: (list 5 uint),
    created-at: uint,
    rendered: bool
  }
)

(define-map soundtrack-library
  { cue-id: uint }
  {
    name-hash: (buff 32),
    mood-type: uint,
    tempo: uint,
    intensity: uint,
    duration: uint,
    created-by: principal
  }
)

(define-map lighting-presets
  { preset-id: uint }
  {
    name-hash: (buff 32),
    lighting-level: uint,
    color-grading: uint,
    ambient-intensity: uint,
    contrast-level: uint,
    creator: principal
  }
)

(define-map visual-effect-configs
  { effect-id: uint }
  {
    effect-type: uint,
    intensity: uint,
    duration: uint,
    trigger-mood: uint
  }
)

(define-map mood-mappings
  { message-mood: uint }
  {
    recommended-soundtrack: uint,
    recommended-lighting: uint,
    recommended-color: uint,
    effect-intensity: uint
  }
)

;; Private Functions

(define-private (calculate-lighting-intensity (mood uint) (base-level uint))
  (if (or (is-eq mood mood-tension) (is-eq mood mood-mystery))
    lighting-dim
    (if (is-eq mood mood-triumph)
      lighting-bright
      base-level
    )
  )
)

(define-private (select-color-grading (mood uint))
  (if (is-eq mood mood-joy)
    color-warm
    (if (is-eq mood mood-sorrow)
      color-desaturated
      (if (is-eq mood mood-tension)
        color-noir
        (if (is-eq mood mood-triumph)
          color-vibrant
          color-cool
        )
      )
    )
  )
)

(define-private (determine-soundtrack-tempo (mood uint) (intensity uint))
  (if (>= intensity u7)
    tempo-frantic
    (if (>= intensity u5)
      tempo-fast
      (if (>= intensity u3)
        tempo-moderate
        tempo-slow
      )
    )
  )
)

(define-private (build-visual-effects (mood uint) (intensity uint))
  (list 
    (if (> intensity u5) u1 u0)  ;; Particle effects
    (if (is-eq mood mood-mystery) u1 u0)  ;; Fog/haze
    (if (is-eq mood mood-triumph) u1 u0)  ;; Light rays
    (if (> intensity u7) u1 u0)  ;; Camera shake
    (if (is-eq mood mood-tension) u1 u0)  ;; Vignette
  )
)

;; Public Functions

;; Create a new cinematic scene for a message
(define-public (create-scene 
  (message-id uint) 
  (mood-type uint) 
  (base-intensity uint))
  (let (
    (new-scene-id (+ (var-get scene-counter) u1))
    (lighting (calculate-lighting-intensity mood-type lighting-normal))
    (color (select-color-grading mood-type))
    (effects (build-visual-effects mood-type base-intensity))
  )
    (asserts! (var-get rendering-enabled) err-unauthorized)
    (asserts! (<= mood-type mood-mystery) err-invalid-input)
    (asserts! (<= base-intensity u10) err-invalid-input)
    
    (map-set scenes
      { scene-id: new-scene-id }
      {
        message-id: message-id,
        owner: tx-sender,
        mood-type: mood-type,
        lighting-level: lighting,
        color-grading: color,
        soundtrack-cue: u0,
        visual-effects: effects,
        created-at: stacks-block-height,
        rendered: false
      }
    )
    (var-set scene-counter new-scene-id)
    (ok new-scene-id)
  )
)

;; Add a soundtrack cue to the library
(define-public (add-soundtrack-cue
  (name-hash (buff 32))
  (mood-type uint)
  (intensity uint)
  (duration uint))
  (let (
    (new-cue-id (+ (var-get preset-counter) u1))
    (tempo (determine-soundtrack-tempo mood-type intensity))
  )
    (asserts! (<= mood-type mood-mystery) err-invalid-input)
    (asserts! (<= intensity u10) err-invalid-input)
    (asserts! (> duration u0) err-invalid-input)
    
    (map-set soundtrack-library
      { cue-id: new-cue-id }
      {
        name-hash: name-hash,
        mood-type: mood-type,
        tempo: tempo,
        intensity: intensity,
        duration: duration,
        created-by: tx-sender
      }
    )
    (var-set preset-counter new-cue-id)
    (ok new-cue-id)
  )
)

;; Apply soundtrack to a scene
(define-public (apply-soundtrack (scene-id uint) (cue-id uint))
  (let (
    (scene-data (unwrap! (map-get? scenes { scene-id: scene-id }) err-not-found))
    (soundtrack (unwrap! (map-get? soundtrack-library { cue-id: cue-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner scene-data)) err-unauthorized)
    (asserts! (not (get rendered scene-data)) err-already-configured)
    
    (map-set scenes
      { scene-id: scene-id }
      (merge scene-data { soundtrack-cue: cue-id })
    )
    (ok true)
  )
)

;; Create a custom lighting preset
(define-public (create-lighting-preset
  (name-hash (buff 32))
  (lighting-level uint)
  (color-grading uint)
  (ambient-intensity uint)
  (contrast-level uint))
  (let (
    (new-preset-id (+ (var-get preset-counter) u1))
  )
    (asserts! (<= lighting-level lighting-dramatic) err-invalid-input)
    (asserts! (<= color-grading color-desaturated) err-invalid-input)
    (asserts! (<= ambient-intensity u10) err-invalid-input)
    (asserts! (<= contrast-level u10) err-invalid-input)
    
    (map-set lighting-presets
      { preset-id: new-preset-id }
      {
        name-hash: name-hash,
        lighting-level: lighting-level,
        color-grading: color-grading,
        ambient-intensity: ambient-intensity,
        contrast-level: contrast-level,
        creator: tx-sender
      }
    )
    (var-set preset-counter new-preset-id)
    (ok new-preset-id)
  )
)

;; Apply lighting preset to a scene
(define-public (apply-lighting-preset (scene-id uint) (preset-id uint))
  (let (
    (scene-data (unwrap! (map-get? scenes { scene-id: scene-id }) err-not-found))
    (preset (unwrap! (map-get? lighting-presets { preset-id: preset-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner scene-data)) err-unauthorized)
    (asserts! (not (get rendered scene-data)) err-already-configured)
    
    (map-set scenes
      { scene-id: scene-id }
      (merge scene-data {
        lighting-level: (get lighting-level preset),
        color-grading: (get color-grading preset)
      })
    )
    (ok true)
  )
)

;; Update scene mood dynamically
(define-public (update-scene-mood (scene-id uint) (new-mood uint))
  (let (
    (scene-data (unwrap! (map-get? scenes { scene-id: scene-id }) err-not-found))
    (new-lighting (calculate-lighting-intensity new-mood (get lighting-level scene-data)))
    (new-color (select-color-grading new-mood))
  )
    (asserts! (is-eq tx-sender (get owner scene-data)) err-unauthorized)
    (asserts! (not (get rendered scene-data)) err-already-configured)
    (asserts! (<= new-mood mood-mystery) err-invalid-input)
    
    (map-set scenes
      { scene-id: scene-id }
      (merge scene-data {
        mood-type: new-mood,
        lighting-level: new-lighting,
        color-grading: new-color
      })
    )
    (ok true)
  )
)

;; Configure visual effect
(define-public (configure-visual-effect
  (effect-type uint)
  (intensity uint)
  (duration uint)
  (trigger-mood uint))
  (let (
    (effect-id (+ (var-get preset-counter) u1))
  )
    (asserts! (<= intensity u10) err-invalid-input)
    (asserts! (> duration u0) err-invalid-input)
    (asserts! (<= trigger-mood mood-mystery) err-invalid-input)
    
    (map-set visual-effect-configs
      { effect-id: effect-id }
      {
        effect-type: effect-type,
        intensity: intensity,
        duration: duration,
        trigger-mood: trigger-mood
      }
    )
    (var-set preset-counter effect-id)
    (ok effect-id)
  )
)

;; Create mood mapping for automatic styling
(define-public (create-mood-mapping
  (message-mood uint)
  (soundtrack-id uint)
  (lighting-id uint)
  (color-id uint)
  (effect-intensity uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= message-mood mood-mystery) err-invalid-input)
    (asserts! (<= effect-intensity u10) err-invalid-input)
    
    (map-set mood-mappings
      { message-mood: message-mood }
      {
        recommended-soundtrack: soundtrack-id,
        recommended-lighting: lighting-id,
        recommended-color: color-id,
        effect-intensity: effect-intensity
      }
    )
    (ok true)
  )
)

;; Finalize and render scene
(define-public (render-scene (scene-id uint))
  (let (
    (scene-data (unwrap! (map-get? scenes { scene-id: scene-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get owner scene-data)) err-unauthorized)
    (asserts! (not (get rendered scene-data)) err-already-configured)
    
    (map-set scenes
      { scene-id: scene-id }
      (merge scene-data { rendered: true })
    )
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-scene (scene-id uint))
  (ok (map-get? scenes { scene-id: scene-id }))
)

(define-read-only (get-soundtrack-cue (cue-id uint))
  (ok (map-get? soundtrack-library { cue-id: cue-id }))
)

(define-read-only (get-lighting-preset (preset-id uint))
  (ok (map-get? lighting-presets { preset-id: preset-id }))
)

(define-read-only (get-visual-effect (effect-id uint))
  (ok (map-get? visual-effect-configs { effect-id: effect-id }))
)

(define-read-only (get-mood-mapping (message-mood uint))
  (ok (map-get? mood-mappings { message-mood: message-mood }))
)

(define-read-only (get-scene-counter)
  (ok (var-get scene-counter))
)

(define-read-only (get-preset-counter)
  (ok (var-get preset-counter))
)

;; Admin Functions

(define-public (toggle-rendering)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set rendering-enabled (not (var-get rendering-enabled)))
    (ok (var-get rendering-enabled))
  )
)

