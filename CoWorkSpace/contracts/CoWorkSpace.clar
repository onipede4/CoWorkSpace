;; CoWorkSpace - Blockchain-based Shared Workspace Rental Smart Contract
;; Manages workspace rentals with block-height based booking tracking

;; Constants
(define-constant SPACE_MANAGER tx-sender)
(define-constant ERR_ACCESS_DENIED (err u200))
(define-constant ERR_INVALID_BOOKING_DURATION (err u201))
(define-constant ERR_INSUFFICIENT_FUNDS (err u202))
(define-constant ERR_BOOKING_ACTIVE (err u203))
(define-constant ERR_NO_BOOKING (err u204))
(define-constant ERR_BOOKING_EXPIRED (err u205))
(define-constant ERR_INVALID_WORKSPACE (err u206))

;; Data Variables
(define-data-var workspace-manager principal tx-sender)
(define-data-var next-tenant-id uint u1)

;; Data Maps
(define-map workspace-types
  { workspace-id: uint }
  {
    designation: (string-ascii 64),
    hourly-rate: uint,
    min-booking: uint,
    max-booking: uint,
    available: bool
  }
)

(define-map tenant-bookings
  { tenant: principal }
  {
    tenant-id: uint,
    workspace-id: uint,
    booking-start: uint,
    booking-end: uint,
    auto-renewal: bool,
    total-cost: uint
  }
)

(define-map booking-ledger
  { tenant-id: uint }
  {
    tenant: principal,
    workspace-id: uint,
    booking-start: uint,
    booking-end: uint,
    auto-renewal: bool,
    total-cost: uint,
    reservation-active: bool
  }
)

;; Initialize default workspace types
(map-set workspace-types
  { workspace-id: u1 }
  {
    designation: "Hot Desk",
    hourly-rate: u5,
    min-booking: u4320,    ;; ~30 days
    max-booking: u52560,   ;; ~365 days
    available: true
  }
)

(map-set workspace-types
  { workspace-id: u2 }
  {
    designation: "Private Office",
    hourly-rate: u18,
    min-booking: u4320,
    max-booking: u52560,
    available: true
  }
)

;; Read-only functions

(define-read-only (get-workspace-type (workspace-id uint))
  (map-get? workspace-types { workspace-id: workspace-id })
)

(define-read-only (get-tenant-booking (tenant principal))
  (map-get? tenant-bookings { tenant: tenant })
)

(define-read-only (get-booking-by-id (tenant-id uint))
  (map-get? booking-ledger { tenant-id: tenant-id })
)

(define-read-only (has-active-booking (tenant principal))
  (match (map-get? tenant-bookings { tenant: tenant })
    booking (>= (get booking-end booking) stacks-block-height)
    false
  )
)

(define-read-only (get-workspace-blocks-remaining (tenant principal))
  (match (map-get? tenant-bookings { tenant: tenant })
    booking 
      (if (>= (get booking-end booking) stacks-block-height)
        (some (- (get booking-end booking) stacks-block-height))
        (some u0)
      )
    none
  )
)

(define-read-only (calculate-rental-fee (workspace-id uint) (booking-blocks uint))
  (match (map-get? workspace-types { workspace-id: workspace-id })
    workspace 
      (if (and (>= booking-blocks (get min-booking workspace))
               (<= booking-blocks (get max-booking workspace))
               (get available workspace))
        (ok (* (get hourly-rate workspace) booking-blocks))
        ERR_INVALID_BOOKING_DURATION
      )
    ERR_INVALID_WORKSPACE
  )
)

(define-read-only (get-workspace-manager)
  (var-get workspace-manager)
)

;; Public functions

(define-public (book-workspace (workspace-id uint) (booking-blocks uint) (auto-renewal bool))
  (let (
    (tenant tx-sender)
    (current-block stacks-block-height)
    (tenant-id (var-get next-tenant-id))
  )
    ;; Check if tenant already has active booking
    (asserts! (not (has-active-booking tenant)) ERR_BOOKING_ACTIVE)
    
    ;; Validate workspace and calculate fee
    (match (calculate-rental-fee workspace-id booking-blocks)
      ok-value (let ((total-fee ok-value))
        ;; Create tenant booking
        (map-set tenant-bookings
          { tenant: tenant }
          {
            tenant-id: tenant-id,
            workspace-id: workspace-id,
            booking-start: current-block,
            booking-end: (+ current-block booking-blocks),
            auto-renewal: auto-renewal,
            total-cost: total-fee
          }
        )
        
        ;; Create booking ledger entry
        (map-set booking-ledger
          { tenant-id: tenant-id }
          {
            tenant: tenant,
            workspace-id: workspace-id,
            booking-start: current-block,
            booking-end: (+ current-block booking-blocks),
            auto-renewal: auto-renewal,
            total-cost: total-fee,
            reservation-active: true
          }
        )
        
        ;; Increment tenant ID counter
        (var-set next-tenant-id (+ tenant-id u1))
        
        ;; Transfer rental fee
        (try! (stx-transfer? total-fee tenant (var-get workspace-manager)))
        
        (ok tenant-id)
      )
      err-value (err err-value)
    )
  )
)

(define-public (extend-booking (additional-blocks uint))
  (let (
    (tenant tx-sender)
  )
    (match (map-get? tenant-bookings { tenant: tenant })
      booking
      (let (
        (workspace-id (get workspace-id booking))
        (current-end (get booking-end booking))
        (new-end (+ current-end additional-blocks))
      )
        ;; Calculate additional fee
        (match (calculate-rental-fee workspace-id additional-blocks)
          ok-value (let ((additional-fee ok-value))
            ;; Update tenant booking
            (map-set tenant-bookings
              { tenant: tenant }
              (merge booking {
                booking-end: new-end,
                total-cost: (+ (get total-cost booking) additional-fee)
              })
            )
            
            ;; Update booking ledger
            (map-set booking-ledger
              { tenant-id: (get tenant-id booking) }
              (merge (unwrap-panic (map-get? booking-ledger { tenant-id: (get tenant-id booking) })) {
                booking-end: new-end,
                total-cost: (+ (get total-cost booking) additional-fee)
              })
            )
            
            ;; Transfer additional fee
            (try! (stx-transfer? additional-fee tenant (var-get workspace-manager)))
            
            (ok new-end)
          )
          err-value (err err-value)
        )
      )
      ERR_NO_BOOKING
    )
  )
)

(define-public (cancel-booking)
  (let (
    (tenant tx-sender)
  )
    (match (map-get? tenant-bookings { tenant: tenant })
      booking
      (begin
        ;; Mark booking as inactive
        (map-set booking-ledger
          { tenant-id: (get tenant-id booking) }
          (merge (unwrap-panic (map-get? booking-ledger { tenant-id: (get tenant-id booking) })) {
            reservation-active: false,
            auto-renewal: false
          })
        )
        
        ;; Update tenant booking
        (map-set tenant-bookings
          { tenant: tenant }
          (merge booking {
            auto-renewal: false,
            booking-end: stacks-block-height  ;; End immediately
          })
        )
        
        (ok true)
      )
      ERR_NO_BOOKING
    )
  )
)

(define-public (toggle-auto-renewal)
  (let (
    (tenant tx-sender)
  )
    (match (map-get? tenant-bookings { tenant: tenant })
      booking
      (let (
        (new-auto-renewal (not (get auto-renewal booking)))
      )
        ;; Update tenant booking
        (map-set tenant-bookings
          { tenant: tenant }
          (merge booking { auto-renewal: new-auto-renewal })
        )
        
        ;; Update booking ledger
        (map-set booking-ledger
          { tenant-id: (get tenant-id booking) }
          (merge (unwrap-panic (map-get? booking-ledger { tenant-id: (get tenant-id booking) })) {
            auto-renewal: new-auto-renewal
          })
        )
        
        (ok new-auto-renewal)
      )
      ERR_NO_BOOKING
    )
  )
)

;; Admin functions

(define-public (create-workspace-type (designation (string-ascii 64)) (hourly-rate uint) (min-booking uint) (max-booking uint))
  (let (
    (workspace-id (+ u2 (len (list (get-workspace-type u1) (get-workspace-type u2)))))
  )
    (asserts! (is-eq tx-sender (var-get workspace-manager)) ERR_ACCESS_DENIED)
    
    (map-set workspace-types
      { workspace-id: workspace-id }
      {
        designation: designation,
        hourly-rate: hourly-rate,
        min-booking: min-booking,
        max-booking: max-booking,
        available: true
      }
    )
    
    (ok workspace-id)
  )
)

(define-public (update-workspace-type (workspace-id uint) (designation (string-ascii 64)) (hourly-rate uint) (min-booking uint) (max-booking uint) (available bool))
  (begin
    (asserts! (is-eq tx-sender (var-get workspace-manager)) ERR_ACCESS_DENIED)
    (asserts! (is-some (map-get? workspace-types { workspace-id: workspace-id })) ERR_INVALID_WORKSPACE)
    
    (map-set workspace-types
      { workspace-id: workspace-id }
      {
        designation: designation,
        hourly-rate: hourly-rate,
        min-booking: min-booking,
        max-booking: max-booking,
        available: available
      }
    )
    
    (ok true)
  )
)

(define-public (transfer-workspace-management (new-manager principal))
  (begin
    (asserts! (is-eq tx-sender (var-get workspace-manager)) ERR_ACCESS_DENIED)
    (var-set workspace-manager new-manager)
    (ok true)
  )
)