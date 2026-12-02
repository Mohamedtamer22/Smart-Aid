# Phase 0 Audit — Angular 21 Web Dashboard & Organization Portals (`web-dashboard/`)

**Author:** Agent 4 — Senior Angular Dashboard Engineer (`angular-engineer`)  
**Workspace:** `d:\hamo\Projects\SmartAid\web-dashboard`  
**Audit Scope:** Read-only code, architecture, API parity, realtime/WebSocket, map, 7 organization portals, RBAC/security, i18n/RTL, responsive layout, and WCAG 2.1 AA accessibility audit.  
**Safety Framing Compliance (`AGENTS.md` Rule #1):** Smart Aid is framed strictly as a safety-aware coordination and research prototype, never a certified medical device, diagnostic engine, or replacement for official emergency numbers (`123` / `911`).

---

## 1. Executive Summary

The Smart Aid web client (`web-dashboard/`) is an **Angular 21.2 standalone application** (`@angular/core` `^21.2.0`, `@angular/build` `^21.2.7`, TypeScript `~5.9.2`, Vitest `^4.0.8`) with zero third-party UI, map-tile, or WebSocket libraries installed.

### High-Level Readiness Snapshot
1. **Monolithic Single-Component Shell & Zero Routing:** Virtually the entire application lives inside a single root component (`App` — `808` lines in `src/app/app.ts`, `1,233` lines in `src/app/app.html`, `400` lines in `src/app/app.css`) plus two child components (`SpatialMapComponent` and `ResponderDispatchPanelComponent`). `app.routes.ts` is an empty array (`routes: Routes = []`), `<router-outlet>` is never used, and all views switch via an in-memory `activeTab` signal (`8` tabs). There are no URL routes, deep links, or `CanActivateFn` route guards.
2. **Interactive Street Map Gap:** `SpatialMapComponent` is **not** a street-tile map (no Leaflet / MapLibre GL / OpenStreetMap tiles). It renders a custom dark SVG coordinate projection (`900×560` `<svg>`) with lat/lon graticules and an 8-point stylized Nile River polyline. **Street names, road networks, route polylines, and Pharmacy/Laboratory/Blood Bank markers are 100% absent.**
3. **Realtime & Notifications Gap:** There is **zero STOMP/WebSocket client code** in `web-dashboard/`. Instead, `App` runs a `5,000 ms` `setInterval` polling loop (`refreshAll(true)`) firing **up to 23 parallel HTTP GET requests every 5 seconds**. There is **no notification center/inbox** (despite backend `GET /api/notifications` and `PATCH /api/notifications/{id}/read` already existing), no unread badge, no live SOS arrival alert toast, no optional browser sound alert, and no click-to-open SOS alert workflow.
4. **Organization Portals Merged & Incomplete:** Rather than 7 role-scoped, organization-owned portals, all 9 roles enter the same ECC shell where 6 of the 8 sidebar tabs (`overview`, `map`, `hospitals`, `pharmacy`, `bloodbank`, `providers`) lack role guards. Several backend endpoints already exist in Spring Boot (`POST /api/handovers`, `PATCH /api/incidents/{id}/status`, `PATCH /api/ambulances/{id}/status`, `GET/PUT /api/pharmacies/{id}/inventory`, `GET/POST /api/laboratories/{id}/services`, `PUT /api/blood-banks/{id}/inventory/{group}`, `PATCH /api/admin/users/{id}/status`, `PATCH /api/admin/users/{id}/roles`, `/api/disaster/*`, `/api/notifications/*`) **but are uncalled or unrendered in Angular**. Worse, Laboratory result publication submits a hardcoded clinical string (`'Verified Panel Complete — Within Reference Range'`) with zero user input.
5. **Security, Offline Sync, RTL & Accessibility Defects:**
   - **Rule #2 Offline Banner Gap:** 15 of 20 HTTP subscriptions in `refreshAll()` and 7 mutation handlers use silent `error: () => {}` or generic error strings instead of `handleConnError(err)`, masking `status === 0 / 502 / 504` backend-offline failures.
   - **401 Token Refresh Stampede:** Concurrent 401s across the 10–23 parallel polling requests trigger simultaneous `auth.refreshToken()` calls without single-flight locking, and interceptor-triggered `auth.logout()` leaves `App` signals and `pollTimer` dirty in memory.
   - **Partial Arabic/RTL Translation:** Over 80 UI strings across `pharmacy`, `bloodbank`, `providers`, `admin`, all `<th>` table headers, Smart ER cards, and action banners remain hardcoded in English even when `lang() === 'ar'`.

---

## 2. Complete Workspace File Inventory & Git Status (`web-dashboard/`)

Per `AGENTS.md`, **all uncommitted working-tree changes (`M` / `A`) must be preserved** in Phase 6+.

| File Path | Git Status | Lines | Purpose & Current State |
| :--- | :---: | :---: | :--- |
| `web-dashboard/package.json` | Clean | 32 | Angular `^21.2.0`, `rxjs ~7.8.0`, `vitest ^4.0.8`, `jsdom ^28.0.0`. No map or STOMP packages. |
| `web-dashboard/angular.json` | Clean | 74 | `@angular/build:application` & `unit-test`. Initial bundle budget: `500kB` warn / `1MB` error; component CSS: `12kB` warn / `16kB` error. |
| `web-dashboard/tsconfig.json` | Clean | 33 | `strict: true`, `strictTemplates: true`, `noPropertyAccessFromIndexSignature: true`. |
| `web-dashboard/tsconfig.app.json` | Clean | 15 | App TS compilation config (`src/**/*.ts` excluding `*.spec.ts`). |
| `web-dashboard/tsconfig.spec.json` | Clean | 15 | Vitest globals spec config (`vitest/globals`). |
| `web-dashboard/src/index.html` | `M` | 15 | Root HTML with `<meta name="smartaid-api-base" content="">`. |
| `web-dashboard/src/main.ts` | Clean | 6 | Standalone `bootstrapApplication(App, appConfig)`. |
| `web-dashboard/src/styles.css` | `M` | 673 | Design tokens (`--sa-*`), KPI cards, tables, badges, R5 safety banner, reduced-motion media query. |
| `web-dashboard/src/app/app.config.ts` | Clean | 14 | Provides router (`routes`), `HttpClient` with `authInterceptor`, global error listeners. |
| `web-dashboard/src/app/app.routes.ts` | Clean | 3 | **Empty:** `export const routes: Routes = [];`. |
| `web-dashboard/src/app/app.ts` | `M` | 808 | Monolithic shell managing login, 5s polling, 8 tabs, ECC, Smart ER, and partial portal actions. |
| `web-dashboard/src/app/app.html` | `M` | 1,233 | Auth login screen + 9 sandbox role chips + sidebar + 8 tab views (`@if (activeTab() === ...)`). |
| `web-dashboard/src/app/app.css` | `M` | 400 | Login backdrop/cards, 280px sticky sidebar, sticky workspace header, `<= 960px` breakpoint. |
| `web-dashboard/src/app/app.spec.ts` | `M` | 613 | 6 Vitest unit/integration tests covering login, badges, congestion dirty state, RBAC polling, EN/AR toggle, logout cleanup. |
| `web-dashboard/src/app/core/auth.service.ts` | `M` | 148 | `resolveApiBase()`, `login`, `refreshToken`, `logout`, `localStorage` session signal (`smartaid_ecc_session_v1`). |
| `web-dashboard/src/app/core/auth.service.spec.ts` | `A` | 134 | 5 tests for API base URL resolution, session lifecycle, and `SecurityError` resilience. |
| `web-dashboard/src/app/core/auth.interceptor.ts` | Clean | 45 | Attaches `Bearer` JWT; retries single 401 via `auth.refreshToken()`, calls `auth.logout()` on failure. |
| `web-dashboard/src/app/core/ecc.models.ts` | `A` | 238 | Typed interfaces for hospitals, analytics, research, EMS detail, map feed/filters, R5 disclaimers, `parseApiErrorMessage()`. |
| `web-dashboard/src/app/core/ecc-api.service.ts` | `M` | 241 | 31 HTTP methods wrapping subset of `/api/*` endpoints (2 methods unused in UI; ~22 existing backend endpoints missing). |
| `web-dashboard/src/app/core/ecc-api.service.spec.ts` | `A` | 112 | 3 tests verifying EMS detail/dispatch requests, map feed query params, and sandbox status. |
| `web-dashboard/src/app/core/i18n.ts` | `A` | 676 | `ECC_I18N` (`en` & `ar`, ~215 keys each) covering login, sidebar, overview headers, map, and responder dispatch panel. |
| `web-dashboard/src/app/components/spatial-map/spatial-map.component.ts` | `A` | 741 | Custom SVG coordinate projection, deterministic cluster offsets, zoom/pan/keyboard handlers, marker drawer. |
| `web-dashboard/src/app/components/spatial-map/spatial-map.component.html` | `A` | 368 | Filter bar, 5 layer chips, `<svg>` canvas with graticule & stylized Nile path, legend, side drawer. |
| `web-dashboard/src/app/components/spatial-map/spatial-map.component.css` | `A` | 268 | Map toolbar, SVG canvas styles, focus rings, responsive drawer grid. |
| `web-dashboard/src/app/components/spatial-map/spatial-map.component.spec.ts` | `A` | 268 | 4 tests for Cairo bounds, overlap clustering, 5-layer plotting, pan clamping, Escape drawer close, Arabic R5 text. |
| `web-dashboard/src/app/components/responder-dispatch/responder-dispatch-panel.component.ts` | `A` | 242 | Enforces 3-responder active cap, enriches Smart Dispatch candidates, manages task role presets/notes. |
| `web-dashboard/src/app/components/responder-dispatch/responder-dispatch-panel.component.html` | `A` | 217 | Existing responders table + ranked candidate picker + custom task editor + submit footer. |
| `web-dashboard/src/app/components/responder-dispatch/responder-dispatch-panel.component.css` | `A` | 173 | 2-column dispatch grid, candidate cards, task editor styles. |
| `web-dashboard/src/app/components/responder-dispatch/responder-dispatch-panel.component.spec.ts` | `A` | 249 | 3 tests covering 3-slot cap, conflict error alert, stale selection clamping, and Arabic rendering. |

```mermaid
flowchart TD
  subgraph Browser["Angular 21 Web Application (Current State)"]
    App["App Root Component (app.ts / app.html)\n8 In-Memory Signal Tabs • 5s setInterval Polling\nNO Router Outlet • NO Route Guards • NO STOMP Client"]
    Map["SpatialMapComponent\nCustom Dark SVG Graticule (NO Street Tiles / Roads / Polylines)"]
    Dispatch["ResponderDispatchPanelComponent\n1-3 Volunteer Smart Dispatch"]
    Api["EccApiService (31 REST methods)\n+ AuthService + authInterceptor"]
    App --> Map
    App --> Dispatch
    App --> Api
  end

  subgraph Backend["Spring Boot API & Broker (127.0.0.1:8080)"]
    REST_Used["Connected REST Endpoints\n(/api/auth, /api/ems, /api/map/feed, /api/hospitals,\n/api/analytics, partial healthcare & admin)"]
    REST_Unused["Uncalled Existing Backend Endpoints\n(/api/notifications/*, /api/disaster/*, POST /api/handovers,\nPATCH /api/incidents/{id}/status, PATCH /api/ambulances/{id}/status,\n/api/medicines, /api/pharmacies/{id}/inventory,\n/api/laboratories/{id}/services, PATCH /api/admin/users/{id}/roles)"]
    WS["STOMP WebSocket (/ws)\n/topic/incidents/{id}"]
  end

  Api -->|"10-23 HTTP GETs every 5s"| REST_Used
  Api -.->|"NOT WIRED IN ANGULAR"| REST_Unused
  App -.->|"0% IMPLEMENTED IN ANGULAR"| WS
```

---

## 3. Core Dashboard Domains Audit

### 3.1 Emergency Command Center (ECC) (`overview` & `analytics` tabs)

| Requirement | Status | Implementation Evidence & Concrete Gaps |
| :--- | :---: | :--- |
| **Live Incidents List** | **Partially Implemented** | `App.refreshAll()` (`app.ts:397-404`) calls `GET /api/ems/dashboard` for `EMS`/`ADMIN` and renders truncated ID, `emergencyType`, `priority`, `status`, coordinates, `createdAt`, and 3 buttons (`Smart ER`, `Responders`, `Assign EMS`) (`app.html:457-510`). **Gaps:** Non-`EMS`/`ADMIN` roles can still click `overview` and see an empty table; no sorting or pagination. |
| **Incident Details View** | **Missing / Unrendered** | `EccApiService.getEmsIncidentDetail(id)` (`GET /api/ems/incidents/{id}`) fetches `EmsIncidentDetail { incident, notes, timeline, responders }`, **but only `responders` is rendered inside `ResponderDispatchPanelComponent`**. `detail.notes`, reporter context, triage tag, assigned ambulance, and selected hospital are **never rendered anywhere in `app.html`**. |
| **Status Timeline & Lifecycle Controls** | **Missing / Unrendered** | `EmsIncidentDetail.timeline` (`EmsTimelineEvent[]`: `fromStatus`, `toStatus`, `reason`, `createdAt`) is typed in `ecc.models.ts:104-109` and returned by backend, **but 0% rendered in HTML**. Furthermore, backend `PATCH /api/incidents/{id}/status` (`IncidentController.java:47`) is **not wired in `EccApiService`**, so ECC/EMS operators have no UI to advance an incident beyond `EMS_ASSIGNED` (`AMBULANCE_ASSIGNED -> IN_TRANSIT -> HOSPITAL_SELECTED -> AT_HOSPITAL -> RESOLVED` or `CANCELLED`). |
| **Search & Structured Filters** | **Partially Implemented** | Free-text substring filter `incidentFilter` (`app.ts:116-124`) matches `id`, `emergencyType`, `priority`, `status`. **Gaps:** No structured dropdown filters (status, priority, emergency type, triage tag, unassigned-only) on the ECC queue table itself. |
| **Operational Counters (KPIs)** | **Partially Implemented (Has Bug)** | 4 KPI cards (`app.html:380-432`): Active SOS, Verified Hospitals, Fleet & AEDs, Connected Care Queue. **Defect:** Connected Care Queue (`pendingOrders().length + bloodRequests().length + handovers().length`, `app.html:429`) undercounts for `EMS` and `HOSPITAL` operators because `pendingOrders()` is only fetched for `PHARMACIST`/`ADMIN` (`app.ts:442`). Sidebar badge counts also show `0` for role-gated collections on visible tabs. |
| **Analytics & Research Reports** | **Partially Implemented** | `analytics` tab (`app.html:1094-1229`) connects to `GET /api/analytics/dashboard`, `GET /api/analytics/research/smart-er-comparison`, and `GET /api/analytics/sandbox-status`. Displays R5 adapter cards, mean Smart ER vs Nearest vs Seeded Random bars, avg response time, and volunteer acceptance rate. **Gaps:** `AnalyticsOverview.incidentsByType` (`Record<string, number>`), `incidentsByPriority` (`Record<string, number>`), and per-incident `ResearchReport.benchmarks` (`ResearchComparison[]`) are fetched and typed in `ecc.models.ts:38-39,72` **but never rendered in `app.html`**. No exportable report view. |

---

### 3.2 Interactive Street Map (`SpatialMapComponent`)

| Requirement | Status | Implementation Evidence & Concrete Gaps |
| :--- | :---: | :--- |
| **Map Library / Street Tiles** | **Missing (Critical Gap)** | **No map library (`leaflet` / `maplibre-gl`) and no street tiles (OSM raster/vector) are used.** `SpatialMapComponent` (`spatial-map.component.ts:29-198`, `spatial-map.component.html:137-273`) draws a dark navy `<svg viewBox="0 0 900 560">` with a `32×32` micro-grid and lat/lon degree lines. |
| **Street Names & Road Detail** | **Missing (0%)** | Zero streets, avenues, districts, landmarks, or road geometry exist—only an 8-vertex hardcoded polyline approximating the Nile River (`NILE_RIVER_POINTS`, `spatial-map.component.ts:189-198`). Operators cannot visually identify Cairo streets, bridges, or intersections around an SOS incident. |
| **Incident, Volunteer, Ambulance, Hospital & AED Markers** | **Partially Implemented (SVG Only)** | Consumes `GET /api/map/feed` and plots 5 marker kinds (`incident`, `responder`, `hospital`, `aed`, `ambulance`) with deterministic spiral de-clustering (`applyDeterministicOverlapOffsets`), null-coordinate guard (`isValidCoordinate`), layer toggle chips, and click-to-inspect drawer (`spatial-map.component.html:290-366`). **Gaps:** Plotted on abstract SVG grid rather than real streets. |
| **Healthcare Organization Markers (Pharmacies, Labs, Blood Banks)** | **Missing (0%)** | `MapFeedResponse` (`ecc.models.ts:183-192`), `MapFilterState` (`ecc.models.ts:194-203`), and `SpatialMapComponent` have **no layers or markers** for verified **Pharmacies**, **Laboratories**, **Blood Banks**, or **Doctors/Clinics**, even though coordinates exist for healthcare entities. |
| **Route Polylines** | **Missing (0%)** | Zero route polylines or dispatch vectors connecting Responder/Ambulance → Incident → Recommended/Selected Hospital. (Only 16px cluster leader lines exist for co-located markers.) |
| **Legend & Refresh** | **Implemented (SVG Scope)** | Includes 5-symbol legend + omitted-GPS counter (`spatial-map.component.html:277-286`), manual `Sync Map Feed` button, `Reset Filters`, zoom (`+`/`-`/wheel), pan (drag/arrow keys), `Fit All`, and `Cairo` center reset. |
| **Arabic / English Map Labels** | **Partially Implemented / Defective** | Toolbar, drawer labels, and R5 disclaimer switch EN/AR via `ECC_I18N`, **but:** (1) there are no bilingual/Arabic street labels on the map, (2) marker `sublabel` strings in `spatial-map.component.ts:654,675` (`'Active Mission'`, `'Available'`, `'Offline'`, `'% congestion'`) are hardcoded English inside ARIA labels and SVG `<title>` tooltips, and (3) `<select>` filter options (`CRITICAL`, `SEARCHING`, `CARDIAC`, etc., `spatial-map.component.html:34-66`) render raw uppercase English enum tokens in Arabic mode. |

---

### 3.3 Realtime & Notifications

| Requirement | Status | Implementation Evidence & Concrete Gaps |
| :--- | :---: | :--- |
| **Authenticated STOMP / WebSocket Connection** | **Missing (0%)** | Zero WebSocket or STOMP client code exists in `web-dashboard/` (`package.json` has no `@stomp/stompjs`). Instead, `App.startPolling()` (`app.ts:258-266`) runs a 5-second `setInterval` firing 10–23 REST calls per tick. *(Cross-tier note: Backend `WebSocketConfig.java` exposes `/ws` with `Bearer` token auth in `WebSocketAuthorizationInterceptor.java`, but currently restricts subscriptions strictly to `/topic/incidents/{incidentId}`—global ECC/portal/user notification topics must be added in Phase 3 alongside Angular STOMP client in Phase 6.)* |
| **Automatic Live SOS Arrival Updates (List + Map + Counters + Visible Alert + Sound + Click-to-Open)** | **Missing Push / Partial Polling** | List, map markers, and KPI counters only update on the 5s polling timer (and freeze when `autoRefresh` is paused). **Completely missing (0%):** (1) diff/event detection for newly arrived SOS incidents, (2) high-visibility incoming SOS alert banner/toast, (3) optional browser audio alert (with explicit operator mute/unmute toggle respecting browser autoplay policy), and (4) single-click on the live alert to focus the incident row, pan/zoom the street map marker, and open its detail/dispatch drawer without page refresh. |
| **Notification Center / Inbox & Read/Unread State** | **Missing (0% in Angular; Backend Exists)** | Backend `NotificationController.java` already exposes `GET /api/notifications` and `PATCH /api/notifications/{id}/read`, **but `EccApiService` has zero notification methods** and `app.html` has **no notification bell, unread counter badge, notification inbox drawer/panel, read/unread visual state, mark-all-read action, or deep-link navigation from notification items**. |

---

## 4. Individual Audit of the 7 Organization Portals

> [!IMPORTANT]
> **Architectural Portal Isolation Defect:** None of the 7 organization portals have dedicated routes, layouts, or organization-instance scoping (`myOrganization`). All roles share `App` (`app.html`), see unguarded tabs across unrelated healthcare domains, and receive global multi-organization arrays (`getHospitals()`, `getBloodInventory()`, `getAllLabAppointments()`, `getAllProviderAppointments()`, `getPendingHandovers()`).

### Portal 1 — EMS Portal (Currently Split Across `overview` + `hospitals` Tabs)
- **Implemented & API-Connected:**
  - Live incident queue (`GET /api/ems/dashboard`), claim EMS coordination (`POST /api/ems/incidents/{id}/assign`), multi-responder volunteer Smart Dispatch (`GET /api/smart-dispatch/incidents/{id}/recommendations`, `POST /api/ems/incidents/{id}/assign-responders` via `ResponderDispatchPanelComponent`), Smart ER ranked hospital scoring (`GET /api/smart-er/incidents/{id}/recommendations`), read-only ambulance table (`GET /api/ambulances`).
- **Missing Backend Calls (Backend Already Exists) & Missing Workflows:**
  - **Ambulance Fleet Status & Dispatch Management:** Backend `AmbulanceController.java:41-67` already provides `POST /api/ambulances` (register unit), `GET /api/ambulances/available`, and `PATCH /api/ambulances/{id}/status` (update status & GPS), **none of which exist in `EccApiService` or `app.html`**. Operators cannot change ambulance status (`AVAILABLE`, `DISPATCHED`, `EN_ROUTE`, `AT_SCENE`, `MAINTENANCE`) or assign a specific ambulance vehicle to an incident.
  - **Case Lifecycle Status Management:** Backend `PATCH /api/incidents/{id}/status` (`IncidentController.java:47`) is uncalled; EMS cannot transition incidents through `AMBULANCE_ASSIGNED`, `IN_TRANSIT`, `HOSPITAL_SELECTED`, `AT_HOSPITAL`, or `RESOLVED`, nor bind a chosen Smart ER hospital to the incident.
  - **EMS Clinical Handover Submission:** Backend `MedicalHandoverController.java:26-34` already provides `POST /api/handovers` (`@PreAuthorize("hasAnyRole('EMS', 'ADMIN')")`), **missing from `EccApiService` and `app.html`**. EMS operators have **no form** to create/transmit a pre-arrival clinical handover (`hospitalId`, `triageSummary`, `vitalSigns`, `interventionsAdministered`) to a receiving hospital!
  - **Field Triage Tagging:** Backend `PATCH /api/disaster/incidents/{incidentId}/triage` (`DisasterController.java:52`) is not wired.

### Portal 2 — Hospital Portal (`hospitals` Tab — `app.html:625-743`)
- **Implemented & API-Connected:**
  - Lists verified hospitals (`GET /api/hospitals`) with specialty/resource chips, congestion progress bar, numeric input + `25%`/`50%`/`80%` presets, polling-safe dirty draft tracking (`dirtyCongestionIds`), and `PATCH /api/hospitals/{id}/capacity`.
  - Lists pending clinical handovers (`GET /api/handovers/pending`) and acknowledges receipt (`POST /api/handovers/{id}/acknowledge`).
- **Missing Backend Calls & Missing Workflows:**
  - **Hospital Partner Verification & Own-Facility Scoping:** Backend `GET /api/hospital-partner/me` (`HospitalPartnerController.java:21`) is unused. A `HOSPITAL` user sees `Save Capacity` on **every hospital in the city** instead of managing their own verified hospital profile.
  - **Granular Bed / ICU / ER Capability & Specialty Editing:** Only `estimatedCongestion` (`0–100%`) can be edited. There are **no controls** for ER bed counts, ICU bed counts, ventilator/cath-lab/trauma-bay resource availability, or active specialty readiness.
  - **Incoming Cases Queue & Case Acknowledgement:** No queue of active incidents en route (`HOSPITAL_SELECTED` / `IN_TRANSIT` / `AT_HOSPITAL`) to this hospital, no pre-arrival case acceptance/diversion action, and no history of acknowledged handovers (`GET /api/handovers/{id}` / `GET /api/handovers/incident/{incidentId}`).

### Portal 3 — Doctor Portal (Merged into `providers` Tab — `app.html:897-973`)
- **Implemented & API-Connected:**
  - Lists `providerAppointments` (`GET /api/provider-appointments`) and allows a single `SCHEDULED -> CONFIRMED` transition (`PATCH /api/provider-appointments/{id}/status`).
- **Unrendered Signals, Missing Calls & Missing Workflows:**
  - **No Dedicated Doctor Portal:** Merged with Laboratory Staff inside `Labs & Care Services` (`providers` tab), exposing laboratory queues and `Publish Result` buttons to doctors.
  - **Doctor Profile, Specialty & Duty/Availability Toggle (Unrendered Signal + Missing UI):** `App.refreshAll()` (`app.ts:451`) calls `GET /api/medical-providers` into `this.providers`, **which is never referenced anywhere in `app.html`!** Backend `POST /api/medical-providers` (`MedicalProviderController.java:38`) is also uncalled. Doctors cannot view/edit their profile, specialty, clinic coordinates, or toggle **On-Duty / Available** status.
  - **Assigned Emergency Cases & Clinical Handovers:** No assigned emergency/tele-triage case queue exists for doctors. While `DOCTOR` can fetch `handovers()` (`app.ts:459`), handovers are rendered only on the `hospitals` tab rather than inside a Doctor clinical workspace.
  - **Incomplete Appointment Lifecycle:** Only `Confirm` (`CONFIRMED`) is wired; doctors cannot mark appointments `COMPLETED` or `CANCELLED` (`POST /api/provider-appointments/{appId}/cancel` exists on backend `MedicalProviderController.java:87`, unused in Angular), view patient complaint history, or record consultation notes.

### Portal 4 — Pharmacy Portal (`pharmacy` Tab — `app.html:746-825`)
- **Implemented & API-Connected:**
  - Lists pending medicine orders (`GET /api/pharmacies/orders/pending`) with `Dispatch` (`DISPATCHED`) and `Complete` (`COMPLETED`) buttons (`PATCH /api/pharmacies/orders/{id}/status`).
  - Lists medical deliveries (`GET /api/medical-deliveries`) with `Mark Delivered` (`PATCH /api/medical-deliveries/{trackingCode}/status`).
- **Unrendered Signals, Missing Calls & Missing Workflows:**
  - **Verified Pharmacy Profile (Fetched, Never Rendered):** `this.pharmacies` (`GET /api/pharmacies`, `app.ts:440`) is **never rendered in `app.html`**, and `POST /api/pharmacies` is uncalled. Pharmacists cannot view/manage their verified pharmacy profile, operating hours, or emergency-supply readiness.
  - **Medicine Stock, Price, Active Ingredient & Dosage Catalog (Backend Exists, 0% in Angular):** Backend `PharmacyController.java:49-79` already exposes `GET /api/medicines`, `GET /api/medicines/search`, `GET /api/pharmacies/{pharmacyId}/inventory`, and `PUT /api/pharmacies/{pharmacyId}/inventory/{medicineId}`, **none of which exist in `EccApiService` or `app.html`**. Pharmacists have zero UI to manage medicine catalog items (brand/generic name, active ingredient, dosage form, strength, stock availability, quantity, unit price).
  - **Incomplete Medicine Order & Delivery Creation:** The orders table (`app.html:757-778`) omits **which medicine** was ordered (`medicineId` / name), patient/requester details, and reject/cancel actions, and omits `POST /api/medical-deliveries` (`MedicalDeliveryController.java:32`) to dispatch a courier for an order.
  - **Prescription Review Workflow:** Completely missing (`0%`); UI subtitle notes `(Rx-only orders blocked at API level)` with no prescription metadata review, verification checklist, or pharmacist approval/rejection reason.
  - **Medicine Donation Approvals & Assistance Allocation:** Completely missing (`0%`) across models, `EccApiService`, and UI—no workflow to inspect donated surplus medicines, verify expiry/packaging integrity, approve/reject donations, or allocate donated stock to verified assistance requests.

### Portal 5 — Laboratory Portal (Merged into `providers` Tab — `app.html:897-934`)
- **Implemented & API-Connected:**
  - Lists `labAppointments` (`GET /api/lab-appointments`) and triggers `PUT /api/lab-appointments/{appId}/result`.
- **Unrendered Signals, Clinical Defect & Missing Workflows:**
  - **No Dedicated Laboratory Portal:** Shares `providers` tab with Doctor bookings.
  - **Verified Laboratory Profile (Fetched, Never Rendered):** `this.laboratories` (`GET /api/laboratories`, `app.ts:450`) is **never rendered in `app.html`** (`POST /api/laboratories` also uncalled).
  - **Test Catalog, Categories & Prep Instructions (Backend Exists, 0% in Angular):** Backend `LaboratoryController.java:44-58` already exposes `GET /api/laboratories/{labId}/services` and `POST /api/laboratories/{labId}/services`, **neither of which is wired in `EccApiService` or `app.html`**. Lab staff cannot manage diagnostic test catalogs, test categories (CBC, glucose, kidney, liver, lipid, thyroid, etc.), pricing, availability, or fasting/preparation instructions.
  - **Appointment Status & Home Sample Collection:** Backend `PATCH /api/lab-appointments/{appId}/status` (`LaboratoryController.java:89`) is uncalled in Angular. The appointments table (`app.html:908-927`) hides test name, patient identity, and home-collection address/status (`SCHEDULED -> CONFIRMED -> SAMPLE_COLLECTED -> IN_PROGRESS -> COMPLETED`).
  - **Critical Clinical-Safety Defect — Hardcoded Lab Result Upload (`app.ts:686-694`):** Clicking `Publish Result` immediately sends the hardcoded string `'Verified Panel Complete — Within Reference Range'` with **zero form inputs, zero structured parameter/result entry, zero file/PDF upload, and zero confirmation dialog**, and never links to `GET /api/lab-appointments/{appId}/report`.

### Portal 6 — Blood Bank Portal (`bloodbank` Tab — `app.html:828-894`)
- **Implemented & API-Connected:**
  - Displays `bloodInventory` tiles (`GET /api/blood-banks/inventory`) by blood group (`A+`..`O-`) with unit counts and progress meters.
  - Displays `bloodRequests` (`GET /api/blood-requests`) with a `Fulfill Request` button (`PATCH /api/blood-requests/{reqId}/status` -> `'FULFILLED'`).
- **Dead API Methods, Unrendered Signals & Missing Workflows:**
  - **Verified Blood Bank Profile (Fetched, Never Rendered):** `this.bloodBanks` (`GET /api/blood-banks`, `app.ts:447`) is **never rendered in `app.html`** (`POST /api/blood-banks` also uncalled). Inventory tiles do not indicate which blood bank holds each stock row.
  - **Inventory Stock Editor (Dead Service Method in `EccApiService`):** `EccApiService.updateBloodInventory(bankId, bloodGroup, unitsAvailable)` (`ecc-api.service.ts:181-186`, `PUT /api/blood-banks/{bankId}/inventory/{bloodGroup}`) **is implemented in the service but never called anywhere in `app.ts` or `app.html`!** Blood bank staff cannot edit or replenish blood group unit counts from the UI.
  - **Blood Requests Review Lifecycle:** Only `PENDING -> FULFILLED` exists; missing `APPROVED`, `PARTIAL`, `REJECTED`, `CANCELLED` transitions, hospital/requester clinical urgency details, and role-gating on the `Fulfill Request` button.
  - **Donor Offers, Compatibility Matching & Donor Appointments:** Completely missing (`0%`)—no UI to review available registered donors (privacy-preserving), incoming citizen blood donation offers, preliminary ABO/Rh matching candidates, donor appointment scheduling, or post-donation unit crediting.

### Portal 7 — System Admin Portal (`admin` Tab — `app.html:976-1091`)
- **Implemented & API-Connected:**
  - Lists platform accounts (`GET /api/admin/users`) with client-side search (`userFilter`), role pills, and `ACTIVE`/`DISABLED` badge.
  - Lists volunteers (`GET /api/admin/volunteers`) with `Verify Volunteer` action (`POST /api/admin/volunteers/{userId}/verify`).
  - Displays latest 20 audit log entries (`GET /api/admin/audit-logs`).
- **Dead API Methods, Unrendered Signals & Missing Workflows:**
  - **Admin System Overview (Fetched, Never Rendered):** `this.overview` (`GET /api/admin/overview`, `app.ts:390`) is **never read anywhere in `app.ts` or `app.html`**.
  - **User Status Toggle & Role Management (Dead Service Method + Missing Endpoint):**
    - `EccApiService.updateUserStatus(userId, enabled)` (`ecc-api.service.ts:36-41`, `PATCH /api/admin/users/{id}/status`) **is defined in `EccApiService` but never called in `app.ts` or `app.html`** (no Enable/Disable button on user rows).
    - Backend `PATCH /api/admin/users/{id}/roles` (`AdminController.java:39`) is missing from `EccApiService` and UI; admins cannot grant/revoke roles.
  - **Organization Verification & Onboarding:** Backend `POST /api/admin/hospitals` (`AdminController.java:70`) is unused, and there is **no Admin verification/approval queue** for partner Hospitals (`hospital_partner_requests`), Pharmacies, Laboratories, Blood Banks, or Doctors.
  - **Disaster Mode Command Controls (Backend Exists, 0% in Angular):** Backend `DisasterController.java:24-61` already exposes `GET /api/disaster/status`, `GET /api/disaster/overview`, `POST /api/disaster/activate`, `POST /api/disaster/deactivate`, and `PATCH /api/disaster/incidents/{id}/triage`. **Zero Disaster Mode UI, global alert banner, or activation controls exist in Angular.**
  - **Audit Logs Filtering & Pagination:** `auditLogs().slice(0, 20)` (`app.html:1077`) hard-caps display at 20 rows with no search, action/entity filter, actor/entity ID display, or pagination.

---

## 5. Mandatory 5-Bucket Feature & Portal Classification Matrix

### (1) Fully Implemented & API-Connected
- **Operator JWT Sign-In & Sandbox Role Quick-Picker:** `POST /api/auth/login`, `POST /api/auth/logout`, `resolveApiBase()` override chain (`window.__SMARTAID_API_BASE__` → `<meta>` → `localStorage` → `localhost:8080`), 9 demo role chips, R5 safety disclaimer on login (`auth.service.ts`, `app.html:1-180`).
- **Multi-Responder Volunteer Smart Dispatch (`ResponderDispatchPanelComponent`):** `GET /api/ems/incidents/{id}`, `GET /api/smart-dispatch/incidents/{id}/recommendations`, `POST /api/ems/incidents/{id}/assign-responders`, strict 3-active-slot enforcement, busy/already-assigned conflict blocking, task presets + custom task/notes, HTTP 409 error display, EN/AR localization (`responder-dispatch-panel.component.*`).
- **Smart ER Multi-Factor Recommendations Display:** `GET /api/smart-er/incidents/{id}/recommendations` ranked score cards, ETA display, and formula breakdown chips (`app.html:514-557`).
- **Hospital Congestion Gauge & Dirty-Safe Capacity Save:** `GET /api/hospitals`, `PATCH /api/hospitals/{id}/capacity`, 25%/50%/80% presets, polling-safe dirty state (`app.ts:425-436, 609-642`).
- **R5 Sandbox Adapter Transparency Strip:** `GET /api/analytics/sandbox-status` adapter disclosure cards (`app.html:1205-1228`).
- **Admin Volunteer Verification Action:** `GET /api/admin/volunteers` and `POST /api/admin/volunteers/{id}/verify` (`app.html:1024-1064`).

### (2) Partially Implemented
- **ECC Live Incident Queue & KPIs (`overview` tab):** Shows `GET /api/ems/dashboard` list + `POST /api/ems/incidents/{id}/assign` + text search, **but lacks** incident detail drawer, status timeline rendering, structured filters, status progression (`PATCH /api/incidents/{id}/status`), and accurate cross-role Connected Care Queue counter.
- **Spatial Operations Map (`SpatialMapComponent`):** Plots 5 entity layers from `GET /api/map/feed` with zoom/pan/filters/drawer on a **custom dark SVG grid**, **but lacks** real street tiles (Leaflet/MapLibre + OSM), street/road names, route polylines, Pharmacy/Lab/Blood Bank markers, and localized Arabic marker sublabels/filter options.
- **Smart ER Analytics (`analytics` tab):** Renders top-level KPIs and 3 average comparison bars, **but omits** `incidentsByType`, `incidentsByPriority`, and per-incident `benchmarks` table already returned by backend.
- **Hospital Handovers (`hospitals` tab):** Lists `GET /api/handovers/pending` and acknowledges receipt (`POST /api/handovers/{id}/acknowledge`), **but lacks** incoming en-route emergency cases, bed/ICU/ER capability controls, own-hospital scoping, and acknowledged handover history.
- **Pharmacy Orders & Deliveries (`pharmacy` tab):** Lists pending orders and deliveries with basic `DISPATCHED`/`COMPLETED`/`DELIVERED` buttons, **but omits** ordered medicine names, courier creation (`POST /api/medical-deliveries`), order rejection, catalog/inventory management, prescriptions, and donations.
- **Blood Bank Queue (`bloodbank` tab):** Read-only inventory tiles and one-click `PENDING -> FULFILLED` request action; **lacks** stock editing UI, bank ownership labels, multi-step request review, and donor workflows.
- **Admin Users & Audit Trail (`admin` tab):** Read-only user table (missing status/role edit buttons) and truncated 20-row audit log (missing filters/pagination).

### (3) UI-Only / Static / Dead Code / Missing Backend Calls (Backend Already Exists or Hardcoded Payload)
- **Dead `EccApiService` Methods Never Wired to UI:**
  1. `EccApiService.updateUserStatus(userId, enabled)` (`ecc-api.service.ts:36`) — never called in `app.ts`/`app.html`.
  2. `EccApiService.updateBloodInventory(bankId, bloodGroup, unitsAvailable)` (`ecc-api.service.ts:181`) — never called in `app.ts`/`app.html`.
- **Fetched Signals / DTO Fields Never Rendered in HTML:**
  1. `overview` signal (`GET /api/admin/overview`, `app.ts:72,390`) — 0 references in `app.html`.
  2. `pharmacies` signal (`GET /api/pharmacies`, `app.ts:96,440`) — 0 references in `app.html`.
  3. `bloodBanks` signal (`GET /api/blood-banks`, `app.ts:99,447`) — 0 references in `app.html`.
  4. `laboratories` signal (`GET /api/laboratories`, `app.ts:102,450`) — 0 references in `app.html`.
  5. `providers` signal (`GET /api/medical-providers`, `app.ts:104,451`) — 0 references in `app.html`.
  6. `EmsIncidentDetail.timeline` & `EmsIncidentDetail.notes` (`ecc.models.ts:126-127`) — 0 references in `app.html` or `responder-dispatch-panel.component.html`.
  7. `AnalyticsOverview.incidentsByType` & `incidentsByPriority` + `ResearchReport.benchmarks` (`ecc.models.ts:38-39,72`) — 0 references in `app.html`.
- **Hardcoded Dummy Clinical Payload:**
  - `App.publishLabResult()` (`app.ts:686-687`) hardcodes `'Verified Panel Complete — Within Reference Range'` instead of collecting real lab parameters or uploading a report file.
- **Existing Spring Boot Endpoints Completely Missing from `EccApiService`:**
  - Notifications: `GET /api/notifications`, `PATCH /api/notifications/{id}/read`
  - Disaster Mode: `GET /api/disaster/status`, `GET /api/disaster/overview`, `POST /api/disaster/activate`, `POST /api/disaster/deactivate`, `PATCH /api/disaster/incidents/{incidentId}/triage`
  - Incident Lifecycle: `PATCH /api/incidents/{id}/status`, `GET /api/incidents/{id}`
  - Ambulances: `POST /api/ambulances`, `GET /api/ambulances/available`, `PATCH /api/ambulances/{id}/status`
  - Handovers: `POST /api/handovers`, `GET /api/handovers/{id}`, `GET /api/handovers/incident/{incidentId}`
  - Hospital Partner: `GET /api/hospital-partner/me`, `POST /api/admin/hospitals`
  - Pharmacy Catalog & Stock: `GET /api/medicines`, `GET /api/medicines/search`, `GET /api/pharmacies/{id}/inventory`, `PUT /api/pharmacies/{id}/inventory/{medicineId}`, `POST /api/pharmacies`, `POST /api/medical-deliveries`
  - Laboratory Services & Status: `GET /api/laboratories/{labId}/services`, `POST /api/laboratories/{labId}/services`, `PATCH /api/lab-appointments/{appId}/status`, `GET /api/lab-appointments/{appId}/report`, `POST /api/laboratories`
  - Doctor Providers: `POST /api/medical-providers`, `POST /api/provider-appointments/{appId}/cancel`
  - Admin Roles: `PATCH /api/admin/users/{id}/roles`

### (4) Missing Portals & End-to-End Workflows
- **Angular Router Architecture & Dedicated Role-Scoped Portal Routes:** `/login`, `/ecc`, `/map`, `/portals/ems`, `/portals/hospital`, `/portals/doctor`, `/portals/pharmacy`, `/portals/lab`, `/portals/blood-bank`, `/admin`, `/analytics`, `/notifications` with `CanActivateFn` role guards.
- **Authenticated STOMP/WebSocket Realtime Service (`RealtimeService`):** Live subscriptions to incident, dispatch, portal queue, disaster mode, and user notification topics with automatic reconnect + REST state resync.
- **Live SOS Arrival Alerting System:** Visual incoming SOS banner/toast + optional Web Audio sound alert toggle + one-click jump to incident detail & street map marker without page refresh.
- **Persistent Notification Center / Inbox Drawer:** Unread bell badge, filterable all/unread feed, mark-read / mark-all-read, click-to-open target entity.
- **Real Interactive Street Map (Leaflet / MapLibre + OSM Tiles):** Street names, road network, healthcare facility layers (Hospital, Pharmacy, Lab, Blood Bank, AED), responder/ambulance live markers, route polylines, bilingual controls.
- **Dedicated Doctor Portal:** Profile/specialty editor, on-duty/availability toggle, assigned emergency cases, clinical handovers, full appointment workflow.
- **Dedicated Laboratory Portal:** Verified lab profile, test catalog & categories (`CBC`, `Glucose`, `Kidney`, `Liver`, `Lipid`, `Thyroid`, etc.) with prep instructions, home sample collection workflow, structured/file lab result upload.
- **Pharmacy Catalog, Prescription Review & Medicine Donations/Assistance Portal:** Stock/price/active-ingredient CRUD, Rx verification, medicine donation inspection/approval, and needy-patient assistance allocation.
- **Blood Bank Donor & Matching Workflow:** Donor availability/offers review, preliminary blood-group compatibility matching, donor appointment scheduling, and unit inventory credit on fulfillment.
- **Admin Organization Verification & Disaster Mode Console:** Verification/approval workflow for Hospitals, Pharmacies, Labs, Blood Banks, and Doctors + Disaster Mode activation/triage dashboard.

### (5) Security, UX, i18n/RTL & Accessibility (WCAG) Defects

| ID | Category | Severity | File & Lines | Defect Description & Impact |
| :--- | :--- | :---: | :--- | :--- |
| **DEF-01** | Offline Sync (`AGENTS.md` #2) | **High** | `app.ts:405-461, 651-713` | 15 GET calls in `refreshAll()` use silent `error: () => {}`, and 7 mutation error callbacks (`acknowledgeHandover`, `advanceOrderStatus`, `advanceDeliveryStatus`, `fulfillBloodRequest`, `publishLabResult`, `confirmProviderAppointment`, `verifyVolunteerAccount`) ignore `err` and show static permission/failure messages instead of calling `handleConnError(err)` on `status === 0 / 502 / 504`. |
| **DEF-02** | Auth / Session Expiry | **High** | `auth.interceptor.ts:26-40`, `app.ts:258-266` | **401 Refresh Stampede & Dirty Logout:** Simultaneous 401s across 10–23 parallel polling requests fire concurrent `/api/auth/refresh` POSTs without a shared single-flight lock (`shareReplay` / `BehaviorSubject`). When refresh fails, `auth.logout()` clears `AuthService.session` **without invoking `App.onLogout()`**, leaving sensitive signals (`users`, `auditLogs`, `liveIncidents`, `handovers`, `labAppointments`) in memory and showing no "Session expired" notice. |
| **DEF-03** | Clinical Safety UX | **Critical** | `app.ts:686-694`, `app.html:921-925` | `publishLabResult()` submits hardcoded `'Verified Panel Complete — Within Reference Range'` on a single click without input fields, file upload, or confirmation. |
| **DEF-04** | RBAC View & Action Gating | **High** | `app.html:205-264, 694, 731, 881` | Sidebar tabs `overview`, `map`, `hospitals`, `pharmacy`, `bloodbank`, `providers` have zero role guards. Action buttons (`Save Capacity`, `Acknowledge Receipt`, `Fulfill Request`) render for unauthorized roles (a `USER` Citizen sees `Fulfill Request` on their own pending blood request, failing with 403 on click). |
| **DEF-05** | Sensitive Data Scoping | **Medium** | `app.html:724-730, 869-886` | Pending clinical handovers (`vitalSigns`, `triageSummary`, `interventionsAdministered`) and blood/lab/provider queues are rendered globally across all organizations without facility ownership filtering or PII masking for non-owning roles. |
| **DEF-06** | Storage Security | **Medium** | `auth.service.ts:63,78,95` | Access and long-lived refresh tokens are persisted together in `localStorage` (`smartaid_ecc_session_v1`), vulnerable to token exfiltration under any XSS vector. |
| **DEF-07** | Arabic i18n Completeness | **High** | `app.html:460-1195`, `app.ts:508-712`, `spatial-map.component.ts:654,675` | **80+ hardcoded English strings** remain untranslated in Arabic mode (`lang() === 'ar'`): entire `pharmacy`, `bloodbank`, `providers`, and `admin` tabs, all 12 table `<thead>` header rows, Smart ER formula/recommendation cards, analytics benchmark labels, map marker sublabels/filter `<option>` enums, and almost all `showBanner()` toast messages. |
| **DEF-08** | RTL Layout Fidelity | **Medium** | `app.html:134`, `app.css:302`, `styles.css:30` | Login submit arrow (`→`) does not mirror (`←`) in `dir="rtl"`; `.side-nav button.active` uses physical `linear-gradient(90deg, ...)` instead of logical inline direction; font stack lacks dedicated Arabic UI typeface (`Cairo` / `Noto Sans Arabic`). |
| **DEF-09** | WCAG 2.1 AA — ARIA & Semantics | **Medium** | `app.html:197, 205-292, 457-1089`, `styles.css:402-453` | (1) No skip-to-main-content link; (2) sidebar nav buttons lack `aria-current="page"`; (3) live sync toggle lacks `aria-pressed`; (4) all 12 `<table class="ecc-table">` elements lack `<caption>`/`aria-label` and `<th scope="col">`; (5) congestion, Smart ER, and blood progress bars lack `role="progressbar"`/`role="meter"` and `aria-valuenow`. |
| **DEF-10** | WCAG 2.1 AA — Targets, Contrast & Responsive | **Medium** | `styles.css:126, 504, 563`, `app.css:154, 198, 371, 389-400` | (1) `.banner-close` (~22×24px), `.input-toggle` (36px high), `.role-chip` (40px), `.lang-btn` (40px), and dispatch checkboxes (16×16px) are below `44×44px`; (2) `.kpi-slash` (`#94a3b8` on `#fff` = `2.56:1`) fails 3:1/4.5:1 contrast and several badges use `10px–10.5px` micro-text; (3) at `<= 960px`, the full sidebar stacks as a ~420px block above page content instead of a collapsible tablet/mobile drawer, and `.header-actions` lacks `flex-wrap: wrap`. |

---

## 6. Recommended Phase 6+ Angular Remediation Blueprint (Read-Only Proposal)

1. **Modular Route & Guard Architecture (`src/app/app.routes.ts` + `core/guards/`):**
   - Replace the monolithic `app.ts`/`app.html` tab switch with lazy-loaded standalone feature routes (`/login`, `/ecc`, `/map`, `/portals/ems`, `/portals/hospital`, `/portals/doctor`, `/portals/pharmacy`, `/portals/laboratory`, `/portals/blood-bank`, `/admin`, `/analytics`, `/notifications`) protected by `authGuard` and `roleGuard(...)`, while preserving all uncommitted M3 components (`SpatialMapComponent`, `ResponderDispatchPanelComponent`, `ecc.models.ts`, `i18n.ts`).
2. **Single-Flight Auth Refresh & Clean Session Expiry (`auth.interceptor.ts` + `auth.service.ts`):**
   - Deduplicate concurrent 401 refresh calls via a shared observable lock; emit a session-expired signal that resets all portal stores cleanly and displays a localized `"Session expired — please sign in again"` banner.
   - Route every HTTP error handler through a centralized offline-aware helper (`status === 0 || 502 || 504` → explicit backend-offline banner, never silent `[]`).
3. **Real Street Map Upgrade (`SpatialMapComponent`):**
   - Integrate **Leaflet** (or **MapLibre GL JS**) with OpenStreetMap street tiles (with graceful fallback to the existing offline SVG projection if internet tile fetch is unreachable in offline sandbox tests!), plotting Incidents, Volunteers, Ambulances, Hospitals, AEDs, Pharmacies, Laboratories, and Blood Banks, plus route polylines (Responder/Ambulance → Incident → Hospital) and bilingual EN/AR legend/popups.
4. **Authenticated STOMP WebSocket + Persistent Notification Center:**
   - Add `@stomp/stompjs` `RealtimeService` connecting to `ws://localhost:8080/ws` with `Authorization: Bearer <token>`, subscribing to ECC SOS feed, role-scoped organization topics, and `/user/queue/notifications`, replacing the 23-endpoint 5s HTTP polling storm with event-driven updates + lightweight fallback health check.
   - Build a header Notification Bell + Inbox Drawer wired to `GET /api/notifications` & `PATCH /api/notifications/{id}/read`, plus an incoming SOS live toast + optional Web Audio chime + one-click open on map/detail.
5. **Complete All 7 Dedicated Organization Portals + Full EN/AR RTL & WCAG AA Polish:**
   - Wire every uncalled backend endpoint and Phase 3+ healthcare/donation/donor/doctor/lab/disaster endpoint, replace the hardcoded lab result string with a real structured/file result form, achieve 100% EN/AR dictionary coverage across all portals/tables/banners, add `Cairo`/`Noto Sans Arabic` typography + RTL icon mirroring, and resolve all ARIA, table scope, progressbar, touch-target (`>= 44px`), and responsive tablet drawer gaps.
