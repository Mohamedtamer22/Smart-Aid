# Smart Aid — Workflow State Machines Contract (Reconciled, M0 / R1)

**Source Basis:** `IncidentStatus.java`, `MissionStatus.java`, `EmsService.java`, `V10__unified_notifications_and_healthcare_workflows.sql`, `SPEC.md` §3.2, and live E2E test assertions (`scripts/e2e/tier1..tier4`).

---

## 1. Emergency Incident (`IncidentStatus`)

| From | Allowed Next (`IncidentStatus.allowedNext()`) | Notes |
|---|---|---|
| `NEW` | `SEARCHING`, `CANCELLED` | `createManual` immediately transitions `NEW -> SEARCHING`. |
| `SEARCHING` | `RESPONDER_ASSIGNED`, `EMS_ASSIGNED`, `AMBULANCE_ASSIGNED`, `CANCELLED` | Reporter may cancel only from `NEW` or `SEARCHING`. `assignResponder` requires `SEARCHING`. |
| `RESPONDER_ASSIGNED` | `EMS_ASSIGNED`, `AMBULANCE_ASSIGNED`, `CANCELLED` | Multi-responder slots 2–3 may attach while active. |
| `EMS_ASSIGNED` | `AMBULANCE_ASSIGNED`, `HOSPITAL_SELECTED`, `CANCELLED` | — |
| `AMBULANCE_ASSIGNED` | `IN_TRANSIT`, `HOSPITAL_SELECTED`, `CANCELLED` | — |
| `IN_TRANSIT` | `HOSPITAL_SELECTED`, `AT_HOSPITAL`, `CANCELLED` | — |
| `HOSPITAL_SELECTED` | `AT_HOSPITAL`, `CANCELLED` | — |
| `AT_HOSPITAL` | `RESOLVED` | — |
| `RESOLVED`, `CANCELLED` | *(terminal)* | — |

- **`EmsService.selectHospital` Rule (M1 Alignment):** Permits `EMS_ASSIGNED | AMBULANCE_ASSIGNED | IN_TRANSIT | HOSPITAL_SELECTED` AND `SEARCHING | RESPONDER_ASSIGNED` (when called from `SEARCHING` or `RESPONDER_ASSIGNED`, records intermediate `EMS_ASSIGNED` -> `HOSPITAL_SELECTED` in `incident_status_history`, preserving `IncidentStatus.allowedNext()`).

---

## 2. Volunteer Mission (`MissionStatus`)

- `ACCEPTED` -> `ARRIVED` | `CANCELLED`
- `ARRIVED` -> `COMPLETED` | `CANCELLED`
- `COMPLETED`, `CANCELLED` -> *(terminal)*
- Active missions = `ACCEPTED` | `ARRIVED` (max 1 active mission per volunteer, max 3 active responders per incident).

---

## 3. Healthcare State Machines (Enforced in M1, Preserving E2E Direct Transitions)

### 3.1 `BloodRequest` (`V10 chk_blood_requests_status`)
- Allowed transitions:
  - `PENDING` -> `APPROVED`, `ALLOCATED`, `PARTIAL`, `FULFILLED`, `REJECTED`, `CANCELLED` *(preserves `T3-PAIR-12` & `T4-SCEN-02` direct `PENDING -> ALLOCATED` / `FULFILLED`)*
  - `APPROVED` -> `ALLOCATED`, `PARTIAL`, `DISPATCHED`, `FULFILLED`, `REJECTED`, `CANCELLED`
  - `ALLOCATED` | `PARTIAL` -> `DISPATCHED`, `FULFILLED`, `CANCELLED` *(preserves `ALLOCATED -> DISPATCHED`)*
  - `DISPATCHED` -> `FULFILLED`, `CANCELLED`
  - Terminal: `FULFILLED`, `REJECTED`, `CANCELLED`
- **Stock & Bank Resolution Rules:**
  - When `blood_requests.blood_bank_id` is `NULL`, `updateBloodRequestStatus` resolves target bank from optional `UpdateStatusRequest.bloodBankId` or caller's owned blood bank and persists `blood_bank_id` (else `400 BLOOD_BANK_REQUIRED`).
  - Entering `ALLOCATED` or direct `FULFILLED` atomically decrements `blood_inventory` once (guarded by `inventory_deducted = true`; throws `409 INSUFFICIENT_STOCK` if insufficient).

### 3.2 `BloodDonationOffer` (`V10 chk_blood_offer_status`)
- `OFFERED` -> `SCHEDULED`, `SCREENING_PENDING`, `COMPLETED`, `DEFERRED`, `CANCELLED`
- `SCHEDULED` -> `SCREENING_PENDING`, `COMPLETED`, `DEFERRED`, `CANCELLED`
- `SCREENING_PENDING` -> `COMPLETED`, `DEFERRED`, `CANCELLED`
- Terminal: `COMPLETED`, `DEFERRED`, `CANCELLED`
- `COMPLETED` + `creditInventory=true` transactionally increments `blood_inventory`.

### 3.3 `LabAppointment` (`V10 chk_lab_appointments_status`)
- `BOOKED` -> `CONFIRMED`, `SAMPLE_COLLECTED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`
- `CONFIRMED` -> `SAMPLE_COLLECTED`, `IN_PROGRESS`, `COMPLETED`, `CANCELLED`
- `SAMPLE_COLLECTED` -> `IN_PROGRESS`, `COMPLETED`, `CANCELLED`
- `IN_PROGRESS` -> `COMPLETED`, `CANCELLED`
- Terminal: `COMPLETED`, `CANCELLED`
- **Result Shortcut Preservation:** `PUT /api/lab-appointments/{appId}/result` is allowed from `BOOKED | CONFIRMED | SAMPLE_COLLECTED | IN_PROGRESS` directly to `COMPLETED` (preserving `T1-F07-05` & `T3-PAIR-13`).

### 3.4 `MedicineOrder` (`V10 chk_medicine_orders_status`)
- `PLACED` -> `CONFIRMED`, `APPROVED`, `DISPENSED`, `DISPATCHED`, `COMPLETED`, `REJECTED`, `CANCELLED` *(preserves E2E `PLACED -> DISPENSED` & `CONFIRMED`)*
- `RX_PENDING` -> `APPROVED`, `REJECTED`, `CANCELLED` *(approved/rejected only via `POST /api/pharmacies/orders/{orderId}/verify-prescription`, which checks & decrements stock atomically on approval)*
- `CONFIRMED` | `APPROVED` -> `DISPENSED`, `DISPATCHED`, `COMPLETED`, `CANCELLED`
- `DISPENSED` -> `DISPATCHED`, `COMPLETED`
- `DISPATCHED` -> `COMPLETED`
- Terminal: `COMPLETED`, `REJECTED`, `CANCELLED`

### 3.5 `MedicineDonation` (`V10 chk_medicine_donations_status`)
- `SUBMITTED` -> `INSPECTION_SCHEDULED`, `APPROVED_STOCKED`, `REJECTED`, `EXPIRED_BLOCKED`
- `INSPECTION_SCHEDULED` -> `APPROVED_STOCKED`, `REJECTED`, `EXPIRED_BLOCKED`
- `APPROVED_STOCKED` -> `ALLOCATED`, `EXPIRED_BLOCKED` *(automatically transitions to `ALLOCATED` when `allocated_quantity == quantity`; transitions to `EXPIRED_BLOCKED` via independent `REQUIRES_NEW` tx if `expiry_date <= today` during review or allocation)*
- Terminal: `ALLOCATED`, `REJECTED`, `EXPIRED_BLOCKED`

### 3.6 `MedicineAssistanceRequest` (`V10 chk_medicine_assistance_status`)
- `PENDING` -> `UNDER_REVIEW`, `ALLOCATED`, `READY_FOR_PICKUP`, `FULFILLED`, `REJECTED`, `CANCELLED`
- `UNDER_REVIEW` -> `ALLOCATED`, `READY_FOR_PICKUP`, `FULFILLED`, `REJECTED`, `CANCELLED`
- `ALLOCATED` -> `READY_FOR_PICKUP`, `FULFILLED`, `CANCELLED`
- `READY_FOR_PICKUP` -> `FULFILLED`, `CANCELLED`
- Terminal: `FULFILLED`, `REJECTED`, `CANCELLED`

### 3.7 `ProviderAppointment`, `MedicalDelivery` & `MedicalHandover`
- **`ProviderAppointment`:** `SCHEDULED` -> `CONFIRMED`, `COMPLETED`, `CANCELLED`; `CONFIRMED` -> `COMPLETED`, `CANCELLED` (`COMPLETED`/`CANCELLED` terminal).
- **`MedicalDelivery`:** `ASSIGNED` -> `PICKED_UP`, `IN_TRANSIT`, `DELIVERED`, `FAILED`, `CANCELLED`; `PICKED_UP` -> `IN_TRANSIT`, `DELIVERED`, `FAILED`; `IN_TRANSIT` -> `DELIVERED`, `FAILED` (`DELIVERED`/`FAILED`/`CANCELLED` terminal).
- **`MedicalHandover`:** `TRANSFERRED` -> `ACKNOWLEDGED` (terminal; sets `acknowledged_at`, `acknowledged_by`, `receiving_staff_name`).
