# Smart Aid Application Security Review

**Review Date:** 2026-11-29  
**Scope:** Spring Security Architecture, JWT & Refresh Token Lifecycle, PostGIS & PostgreSQL Data Isolation, 9-Role RBAC Authorization Boundaries, Deadlock-Free Concurrency Controls, Idempotency, Client Offline Draft Safety, and STOMP Channel Security.  
**Classification:** Internal Technical Audit & Hardening Report

---

## 1. Security Architecture & Controls Overview

| Security Domain | Implemented Control | Live Verification Evidence |
| :--- | :--- | :--- |
| **Credential Storage** | `BCryptPasswordEncoder` (strength 12). Plaintext passwords are never persisted. | **VERIFIED:** Passwords stored only as salted BCrypt hashes in PostgreSQL `users` table; verified in registration & login flows. |
| **Access & Refresh Tokens** | Short-lived HMAC-SHA256 JWT containing user UUID + role claims (`USER`, `VOLUNTEER`, `EMS`, `HOSPITAL`, `ADMIN`, `PHARMACIST`, `LAB_STAFF`, `BLOOD_BANK_STAFF`, `DOCTOR`), paired with SHA-256 hashed rotating refresh tokens. | **VERIFIED:** Validated by `JwtAuthenticationFilter`. Tampered/missing JWT returns HTTP `401 UNAUTHENTICATED`; replayed refresh token returns HTTP `401` (`T2-F02-05`, `T2-F07-04`). |
| **Role-Based Authorization (RBAC) & Validation** | Spring Method Security (`@PreAuthorize`) across 24 controllers (`SecurityConfig.java`), strict Bean Validation on request DTOs & collections (`@NotNull`, size/range bounds), structured error mapping (`GlobalExceptionHandler`). | **VERIFIED:** Tested across all 9 roles (`SecurityRbacWebMvcTest`, `T2-F02-03`, `T4-SCEN-05`), plus negative bounds in `T2-F01-*` & `T2-F04-01`. |
| **Role-Scoped Spatial Privacy** | `MapService` filters standby volunteers and reporter PII strictly by authenticated role (`USER`, `VOLUNTEER`, healthcare roles, `EMS`/`ADMIN`). | **VERIFIED:** Verified in `MapServiceTest` and live E2E `T2-F05-01..03` / `T3-PAIR-02`. |
| **Resource Ownership & Privacy** | Incident detail, medical profile access, emergency contacts, healthcare portals, and notifications enforce owner/tenant isolation in SQL/service checks. | **VERIFIED:** Verified across `T2-F07-05`, `T4-SCEN-05`, and `HealthcareServiceTest`. |
| **SOS Duplicate Protection** | `Idempotency-Key` header with PostgreSQL advisory locking (`pg_advisory_xact_lock`) and canonical SHA-256 request fingerprinting. | **VERIFIED:** Retries return original incident without duplicates; key reuse on different payload returns `409 IDEMPOTENCY_KEY_REUSED` (`T2-F07-01`, `IncidentRequestFingerprintTest`). |
| **Deadlock-Free Multi-Responder Concurrency** | Pessimistic row locks (`SELECT ... FOR UPDATE`) acquired in consistent order (`Incident -> VolunteerProfile` sorted by UUID) across `EmsService` and `VolunteerService`; max 3 active responders enforced. | **VERIFIED:** `EmsMultiResponderServiceTest`, `VolunteerMultiResponderTest`, `T2-F03-01..02`. |
| **WebSocket / STOMP Security** | `WebSocketAuthorizationInterceptor` authenticates `CONNECT` Bearer JWT and authorizes `/topic/incidents/{id}` subscriptions only for reporter, assigned responder, `EMS`, or `ADMIN`. | **VERIFIED:** Live STOMP handshake and cross-user isolation verified (`T1-F07-02`, `T2-F07-05`, `T4-SCEN-05`). |
| **Auth Abuse Protection** | `AuthRateLimitFilter` with sliding-window limiter on `/api/auth/**`. | **VERIFIED:** `AuthRateLimitFilterTest` and `T2-F07-04` (`HTTP 429`). |
| **Client-Side Secret, API Key & Offline Draft Safety** | Tokens stored in `flutter_secure_storage`; `GOOGLE_MAPS_API_KEY` injected only via `--dart-define` / Gradle `manifestPlaceholders` (never committed); `OfflineEmergencyPage` warns responders are **not** alerted until reconnect sync (no fake offline IDs). | **VERIFIED:** `T1-F08-04`, `T1-F11-01..02`, `f11_contracts_and_safety_test.dart`. |

---

## 2. Specific Attack Vectors Mitigated

### 2.1 Replay Attacks & Network Retries
- **Vulnerability:** Under poor cellular emergency conditions, a citizen's mobile client re-transmits an SOS payload after an HTTP timeout, creating multiple active emergency incidents.
- **Mitigation:** The client generates a UUID `Idempotency-Key` before transmission and reuses it on retry. The backend acquires a transaction advisory lock on the key, checks `incident_idempotency_keys`, and returns the existing incident if fingerprints match, returning HTTP 409 Conflict if payload changed.

### 2.2 Unauthorized Incident Cancellation
- **Vulnerability:** A citizen panics or accidentally cancels an incident after volunteer responders or ambulances have already been dispatched.
- **Mitigation:** Server-side state transition rule in `IncidentStatus.canBeCancelledByReporter()` restricts reporter cancellation to `NEW` and `SEARCHING` states. Once in `RESPONDER_ASSIGNED`, `EMS_ASSIGNED`, or later states, cancellation requires coordinator authority (`EMS` or `ADMIN`).

### 2.3 Privilege Escalation via Mass Assignment
- **Vulnerability:** A user registers and submits an administrative/coordinator role (`ADMIN` or `EMS`) in the JSON payload.
- **Mitigation:** `AuthService.register()` explicitly ignores incoming arbitrary role attributes and assigns only `USER`, `VOLUNTEER`, or `HOSPITAL` (pending verification) based on `accountType`. Administrative and EMS credentials cannot be created via public registration.

---

## 3. Operational Security Guidelines for Production Deployment

1. **Production Reverse Proxy & TLS:** Deploy behind an NGINX or Cloudflare reverse proxy with TLS 1.3, HSTS (`Strict-Transport-Security: max-age=31536000; includeSubDomains`), and restrictive Content-Security-Policy (CSP) headers.
2. **Environment Secret Management:** Never commit secrets to source control. In production, inject `JWT_SECRET`, `DB_PASSWORD`, and API keys via cloud secret managers (e.g. AWS Secrets Manager, HashiCorp Vault, or Google Secret Manager).
3. **Push Notification Privacy:** In-flight push notification payloads via FCM or APNs must omit sensitive medical data (e.g., blood types or allergy details) and only convey event notification alerts (`"New incident in your area"`). Sensitive data is retrieved only after an authenticated client fetch over TLS.
