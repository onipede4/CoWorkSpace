# 🏢 CoWorkSpace - Blockchain-based Shared Workspace Rental

A smart contract built on the Stacks blockchain for decentralized, transparent, and secure **workspace rental management**. It allows users to book, extend, and cancel shared workspaces like hot desks and private offices using **block-height-based durations**, with automatic fee calculations and a tenant ledger system. Admins can manage workspace types and transfer management authority.

---

## 📜 Table of Contents

* [Features](#features)
* [Contract Summary](#contract-summary)
* [Data Structures](#data-structures)
* [Error Codes](#error-codes)
* [Function Reference](#function-reference)

  * [Read-Only Functions](#read-only-functions)
  * [Public Functions](#public-functions)
  * [Admin Functions](#admin-functions)
* [Example Usage](#example-usage)
* [Deployment Notes](#deployment-notes)
* [License](#license)

---

## ✅ Features

* Book and extend workspace rentals with automatic STX fee calculation.
* Auto-renewal toggle for convenience.
* Admin-managed workspace types with flexible rate control.
* Immutable audit trail via `booking-ledger`.
* Fine-grained access control using `tx-sender`.

---

## 📘 Contract Summary

* **Contract Name**: `coworkspace`
* **Language**: Clarity (Stacks smart contract language)
* **Manager**: Default to `tx-sender` on deployment.
* **Time Unit**: Uses Stacks `block-height` (\~10 minutes per block).

---

## 🗂️ Data Structures

### `workspace-types (map)`

Stores information about workspace types:

```clarity
{
  workspace-id: uint,
  designation: (string-ascii 64),
  hourly-rate: uint,
  min-booking: uint,
  max-booking: uint,
  available: bool
}
```

### `tenant-bookings (map)`

Tracks each tenant’s active booking:

```clarity
{
  tenant: principal,
  tenant-id: uint,
  workspace-id: uint,
  booking-start: uint,
  booking-end: uint,
  auto-renewal: bool,
  total-cost: uint
}
```

### `booking-ledger (map)`

Immutable log of bookings (by tenant ID):

```clarity
{
  tenant-id: uint,
  tenant: principal,
  workspace-id: uint,
  booking-start: uint,
  booking-end: uint,
  auto-renewal: bool,
  total-cost: uint,
  reservation-active: bool
}
```

---

## ❌ Error Codes

| Error Code | Meaning                  |
| ---------- | ------------------------ |
| `u200`     | Access Denied            |
| `u201`     | Invalid Booking Duration |
| `u202`     | Insufficient Funds       |
| `u203`     | Booking Already Active   |
| `u204`     | No Booking Found         |
| `u205`     | Booking Expired          |
| `u206`     | Invalid Workspace        |

---

## 🧮 Function Reference

### 🔍 Read-Only Functions

| Function                                      | Description                             |
| --------------------------------------------- | --------------------------------------- |
| `get-workspace-type (workspace-id)`           | Returns workspace details               |
| `get-tenant-booking (tenant)`                 | Returns a tenant's current booking      |
| `get-booking-by-id (tenant-id)`               | Returns booking ledger entry            |
| `has-active-booking (tenant)`                 | Checks if tenant has an ongoing booking |
| `get-workspace-blocks-remaining (tenant)`     | Blocks left for tenant's active booking |
| `calculate-rental-fee (workspace-id, blocks)` | Computes rental fee based on duration   |
| `get-workspace-manager`                       | Returns current contract manager        |

---

### 🛠️ Public Functions

#### 🔑 Booking Operations

* `book-workspace (workspace-id, blocks, auto-renewal)`

  * Creates a new booking.
  * Transfers STX fee from tenant to manager.

* `extend-booking (additional-blocks)`

  * Extends current booking.
  * Transfers additional fee.

* `cancel-booking`

  * Ends booking immediately and deactivates it.

* `toggle-auto-renewal`

  * Enables/disables auto-renewal for a booking.

---

### 🔐 Admin Functions

Only callable by the `workspace-manager`.

* `create-workspace-type (designation, hourly-rate, min, max)`

  * Adds a new workspace type.

* `update-workspace-type (id, designation, hourly-rate, min, max, available)`

  * Updates workspace details.

* `transfer-workspace-management (new-manager)`

  * Transfers manager authority to another principal.

---

## 💡 Example Usage

### Book a "Hot Desk" for 4,320 blocks (\~30 days):

```clarity
(book-workspace u1 u4320 true)
```

### Extend booking by 720 blocks (\~5 days):

```clarity
(extend-booking u720)
```

### Cancel your current booking:

```clarity
(cancel-booking)
```

### Admin adds new workspace type:

```clarity
(create-workspace-type "Meeting Room" u10 u1440 u10080)
```

---