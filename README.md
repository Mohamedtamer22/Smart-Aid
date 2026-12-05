<p align="center">
  <img src="docs/assets/smartaid-animated-hero.gif" alt="Smart Aid — The Right Help. At The Right Time." width="100%" />
</p>

<h1 align="center">SMART AID</h1>

<p align="center">
  <strong>The Right Help. At The Right Time.</strong><br/>
  Emergency Response Coordination &amp; Healthcare Support Platform
</p>

<p align="center">
  <a href="https://github.com/Mohamedtamer22/Smart-Aid"><img src="https://img.shields.io/badge/Project-Research%20Prototype-173B63?style=for-the-badge" alt="Research prototype"/></a>
  <a href="https://github.com/Mohamedtamer22/Smart-Aid/commits/main"><img src="https://img.shields.io/badge/Branch-main-147D92?style=for-the-badge" alt="Main branch"/></a>
  <img src="https://img.shields.io/badge/Java-21-orange?style=for-the-badge&logo=openjdk&logoColor=white" alt="Java 21"/>
  <img src="https://img.shields.io/badge/Spring%20Boot-3.5.7-6DB33F?style=for-the-badge&logo=springboot&logoColor=white" alt="Spring Boot 3.5.7"/>
  <img src="https://img.shields.io/badge/Flutter-3.44.8-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter"/>
  <img src="https://img.shields.io/badge/Angular-21-DD0031?style=for-the-badge&logo=angular&logoColor=white" alt="Angular 21"/>
  <img src="https://img.shields.io/badge/PostgreSQL-18-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL 18"/>
</p>

<p align="center">
  <a href="#why-smart-aid">Why Smart Aid</a> •
  <a href="#platform-at-a-glance">Platform</a> •
  <a href="#features">Features</a> •
  <a href="#architecture">Architecture</a> •
  <a href="#get-started">Get Started</a> •
  <a href="#quality--verification">Quality</a> •
  <a href="#downloads-and-project-reports">Documentation</a>
</p>

---

> [!IMPORTANT]
> **Research prototype and safety boundary**
>
> Smart Aid is a human-in-the-loop software prototype for emergency coordination and healthcare-support workflows. It is **not** an emergency dispatch authority, certified medical device, diagnostic system, or substitute for official emergency services, the applicable national emergency number, licensed clinicians, or other authorized responders.
>
> The prototype does not guarantee responder availability, ambulance dispatch, hospital capacity, transport, or treatment. Its triage and destination features provide decision support only. Demo accounts, incidents, and resource records are fictional or locally maintained unless explicitly verified by an authorized source. Never use this software as the sole basis for a real emergency or clinical decision.

## Why Smart Aid

Emergency response involves more than receiving an alert. Information must be captured, understood, routed to eligible people, coordinated across operational roles, and kept traceable as an incident progresses.

**Smart Aid** explores how a connected software platform can support that workflow through a mobile application, an Emergency Command Center, a backend API, and a geospatial database.

The project is developed by **Team FirstLine**. Its guiding principle is:

<p align="center">
  <strong>Technology can improve coordination. Critical decisions stay with authorized humans.</strong>
</p>

## Platform at a glance

<table>
  <tr>
    <td width="50%">
      <h3>01 · Mobile experience</h3>
      Flutter application for citizens, volunteers, and mobile operational workflows.
    </td>
    <td width="50%">
      <h3>02 · Emergency Command Center</h3>
      Angular dashboard for incident monitoring, dispatch coordination, maps, and organization portals.
    </td>
  </tr>
  <tr>
    <td width="50%">
      <h3>03 · Backend services</h3>
      Spring Boot modular monolith providing APIs, authentication, authorization, business rules, and supported real-time events.
    </td>
    <td width="50%">
      <h3>04 · Spatial data layer</h3>
      PostgreSQL 18, PostGIS, and Flyway for persistent records, geospatial queries, and schema evolution.
    </td>
  </tr>
</table>

### The workflow

~~~mermaid
flowchart LR
    A["Citizen"] --> B["Manual SOS"]
    B --> C["Incident intake"]
    C --> D["Structured information"]
    D --> E["Eligible responder ranking"]
    E --> F["Human review & acceptance"]
    F --> G["EMS coordination"]
    G --> H["Explainable hospital comparison"]
    H --> I["Authorized decision & audit trail"]

    classDef citizen fill:#E8F4FF,stroke:#2477B8,color:#12324A
    classDef human fill:#EAF8F0,stroke:#23865A,color:#143C2A
    classDef support fill:#FFF1F2,stroke:#D83B55,color:#5A1724
    class A,B citizen
    class F,G,I human
    class D,E,H support
~~~

## Features

### Citizen mobile application

- Manually initiated SOS with location capture and server confirmation.
- Incident history, detail views, and status timeline.
- Optional structured check-in based on user-reported information.
- Personal medical profile and emergency-contact workflows with access controls.
- In-app notification inbox and incident updates.
- English and Arabic localization, including right-to-left layouts.
- Offline safety content and locally queued requests.

**Offline boundary:** A request queued while the phone has no connection cannot notify responders until connectivity returns and synchronization succeeds.

### Volunteer and first-responder workspace

- Availability, readiness, skills, and location updates.
- Nearby incident visibility governed by server-side eligibility rules.
- Responder ranking using configurable operational factors, including proximity, estimated travel, skills, certification validity, and availability.
- Mission acceptance with concurrency protection.
- Auditable mission-status progression.
- Multi-responder task coordination for supported response roles.
- Training modules and quizzes.

Training completion is an internal application record; it is not an externally accredited qualification.

### EMS Emergency Command Center

- Centralized incident queue and lifecycle views.
- Authorized status transitions and incident history.
- Volunteer and ambulance coordination surfaces.
- Explainable Smart ER hospital comparisons.
- Human confirmation or override of a suggested destination.
- Medical handover and disaster-management workflows backed by configured platform data.

The Command Center is an operational coordination interface for the prototype. It does not directly dispatch national emergency services.

### Healthcare and organization workflows

The repository includes portal and workflow modules of varying implementation maturity for:

| Area | Workflow scope |
|---|---|
| Hospitals | Hospital information and destination-support workflows |
| AED devices | AED resource information |
| Pharmacies | Pharmacy-related workflows |
| Laboratories | Laboratory-related workflows |
| Blood banks | Blood-bank and blood-resource workflows |
| Medical providers | Provider information and supported care workflows |
| Medical delivery | Medical delivery-related workflows |

Integration maturity differs between modules. Local records and seeded fixtures are not equivalent to live feeds from external healthcare providers. Provider connectivity must be configured and independently verified before any real-world use.

### Identity, security, and traceability

- BCrypt password hashing and JWT-based authentication.
- Refresh-token rotation and secure mobile token storage.
- Server-side role-based access control (RBAC).
- User-owned data scoping for supported personal records and incidents.
- Auditable records for important incident and sensitive-data actions.
- Authenticated STOMP/WebSocket communication for supported real-time updates.

The backend—not the client UI—is the authority for access control.

## Decision-support engines

Smart Aid currently uses **documented, deterministic logic** for its decision-support workflows. The current triage component is rule-based; it is not an AI/ML diagnostic model.

| Component | Purpose | Boundary |
|---|---|---|
| Structured triage | Converts user-reported emergency indicators into a preliminary priority suggestion using documented rules. | Not a diagnosis; no clinically validated accuracy claim. |
| Smart Dispatch | Filters and ranks eligible responders using operational suitability factors. | Ranking depends on local data quality and freshness; it cannot guarantee acceptance or arrival. |
| Smart ER | Compares eligible hospital candidates using travel-time estimate, critical-care capability, specialty alignment, and reported congestion. | Uses stored/local resource data, not verified live hospital feeds. EMS retains destination authority. |

### Smart ER scoring model

The documented factor weights are:

| Factor | Weight |
|---|---:|
| Estimated travel-time score | 30% |
| Critical-care capability | 30% |
| Specialty alignment | 25% |
| Reported congestion | 15% |
| **Total** | **100%** |

Recommendations expose their contributing factors so an authorized operator can review and override the ranking. Travel values are estimates, not live traffic measurements or guaranteed arrival times.

## Architecture

Smart Aid uses a **modular monolith** backend. The Flutter and Angular clients communicate with the API; neither client connects directly to PostgreSQL.

~~~mermaid
flowchart TB
    subgraph CLIENTS["Client applications"]
        MOB["Flutter mobile<br/>Citizen · Volunteer · EMS"]
        WEB["Angular 21<br/>Emergency Command Center · Portals"]
    end

    subgraph API_LAYER["Spring Boot 3.5.7 · Java 21"]
        API["REST API"]
        AUTH["Identity · JWT · RBAC"]
        INC["Incident intake · Lifecycle · Audit"]
        DISP["Structured triage · Smart Dispatch"]
        ER["Smart ER · EMS workflows"]
        HC["Healthcare · Resources · Notifications"]
        WS["STOMP / WebSocket"]
        API --> AUTH
        API --> INC
        API --> DISP
        API --> ER
        API --> HC
        API <--> WS
    end

    DB[("PostgreSQL 18<br/>PostGIS")]
    MIG["Flyway migrations<br/>V1–V10"]

    MOB -->|"HTTP(S) / REST<br/>supported STOMP events"| API
    WEB -->|"HTTP(S) / REST<br/>supported real-time updates"| API
    API -->|"JPA / SQL"| DB
    MIG --> DB

    classDef client fill:#EAF4FF,stroke:#2778B8,color:#153653
    classDef api fill:#EAF8F1,stroke:#26835A,color:#163E2C
    classDef data fill:#FFF4E8,stroke:#C47A24,color:#553412
    class MOB,WEB client
    class API,AUTH,INC,DISP,ER,HC,WS api
    class DB,MIG data
~~~

### Main communication paths

| Path | Responsibility |
|---|---|
| REST over HTTP(S) | Application requests and business operations |
| STOMP/WebSocket | Supported real-time updates |
| JPA / SQL | Backend persistence |
| Flyway | Versioned database migrations |
| PostGIS | Spatial queries and geospatial storage |

## Technology stack

| Layer | Current repository configuration |
|---|---|
| Mobile | Flutter 3.44.8, Dart 3.12.2, Riverpod, Dio, Flutter Secure Storage, Geolocator |
| Mobile maps | flutter_map, latlong2, OpenStreetMap standard raster tiles |
| Web | Angular 21.2, TypeScript, RxJS, Leaflet |
| Backend | Java 21, Spring Boot 3.5.7, Spring Security, Spring Data JPA, Bean Validation, WebSocket/STOMP, Actuator, Springdoc OpenAPI |
| Database | PostgreSQL 18, PostGIS, Flyway migrations V1–V10 |
| Testing | JUnit 5, Spring Boot Test, Flutter Test, Angular/Vitest |
| Tooling | Maven Wrapper, Flutter tooling, npm, PowerShell, Git, Git LFS |

## Repository structure

~~~text
Smart-Aid/
├── backend/                  # Spring Boot API, services, tests, migrations
├── mobile/                   # Flutter Android / iOS / desktop client
├── web-dashboard/            # Angular ECC and organization portals
├── database/                 # Native PostgreSQL bootstrap scripts
├── scripts/                  # Windows setup, launch, build, and QA helpers
├── docs/
│   ├── assets/                # README visual assets
│   ├── agent/                 # Traceability and implementation audits
│   └── implementation/        # QA, APK, feature, and integration reports
├── SMARTAID_*_REPORT.md       # Project implementation and verification reports
├── SmartAid-V1.apk            # Historical Android build (Git LFS)
├── SmartAid-V2.apk            # Current repository Android build (Git LFS)
├── final_report.md            # Detailed project report
├── .env.example               # Local configuration template
└── README.md
~~~

## Get started

The primary documented workflow is native development on Windows 10/11. Docker is not required.

### Prerequisites

| Tool | Requirement |
|---|---|
| Git + Git LFS | Required to clone the full repository and retrieve APK artifacts |
| Java JDK | 21 or later |
| PostgreSQL | 18 |
| PostGIS | Compatible extension for PostgreSQL 18 |
| Flutter | 3.44.8 or compatible SDK |
| Dart | 3.12.2 or compatible SDK |
| Android Studio + Android SDK | Required for Android builds and emulator use |
| Node.js + npm | Required for the Angular dashboard |
| PowerShell | Used by the Windows helper scripts |

> [!NOTE]
> The repository contains large Git LFS objects, including Android APKs and generated build artifacts. A full clone may require several gigabytes of disk space.

### 1. Clone the repository

~~~powershell
git lfs install
git clone https://github.com/Mohamedtamer22/Smart-Aid.git
cd Smart-Aid
git lfs pull
~~~

### 2. Provision PostgreSQL and PostGIS

1. Open **database/bootstrap.sql**.
2. Replace the example database password with a strong, unique local password.
3. Execute the script using pgAdmin Query Tool while connected as a PostgreSQL administrator.
4. Confirm that the **smartaid** database and **smartaid_user** role were created.
5. Confirm the PostGIS and pgcrypto extensions are available.

Flyway applies the repository's versioned migrations when the backend starts. Do not manually edit the schema to bypass migrations.

### 3. Configure local environment

~~~powershell
Copy-Item .env.example .env
~~~

Edit **.env** and set:

- **DB_PASSWORD** — the password configured in the database bootstrap script.
- **JWT_SECRET** — a cryptographically random secret of at least 32 bytes.
- **CORS_ALLOWED_ORIGINS** — add the exact trusted local web origin if you open the Angular dashboard over your LAN.

Keep the real **.env** file private. Never commit passwords, JWT secrets, API keys, tokens, or real patient/emergency data.

### 4. Start the local platform

From the repository root, run:

~~~powershell
.\scripts\run-all.ps1
~~~

Or double-click **START_SMART_AID.bat**.

The unified launcher checks/starts the local PostgreSQL process, starts the Spring Boot API, waits for its health endpoint, and starts the Angular dashboard.

Default local addresses:

| Service | Address |
|---|---|
| Angular Emergency Command Center | http://localhost:4200 |
| Backend health | http://localhost:8080/actuator/health |
| Swagger / OpenAPI | http://localhost:8080/swagger-ui/index.html |
| Backend API | http://localhost:8080 |

**Windows PostgreSQL note:** the supplied PostgreSQL helper expects the standard PostgreSQL 18 installation path under **C:\Program Files\PostgreSQL\18**. If PostgreSQL is installed elsewhere, start the correct local PostgreSQL 18 service manually before running the unified launcher.

### 5. Run the Flutter application

Open a second PowerShell terminal:

~~~powershell
cd mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
~~~

Use the appropriate API address for the target:

| Target | API base URL |
|---|---|
| Android Emulator | http://10.0.2.2:8080 |
| Windows / local browser | http://localhost:8080 |
| Physical Android device | http://YOUR_PC_LAN_IP:8080 |

For a physical phone, connect the phone and development computer to the same trusted Wi-Fi network, use the computer's reachable LAN IPv4 address, and allow the required local development traffic through Windows Firewall. The mobile app also provides a server-configuration control for changing the API base URL at runtime.

### 6. Run the Angular dashboard manually

~~~powershell
cd web-dashboard
npm ci
npm start -- --host 0.0.0.0 --port 4200
~~~

Open **http://localhost:4200**. Keep PostgreSQL and the backend running for API-connected dashboard features.

## OpenStreetMap configuration

The current mobile repository uses **flutter_map + OpenStreetMap**, not the Google Maps Flutter SDK. The map implementation references the standard OpenStreetMap raster tile endpoint, uses the `com.smartaid.mobile` package identifier for tile requests, configures the built-in HTTP-aware tile cache, and displays contributor attribution. The release checklist still requires device-level verification of tile policy behavior.

- No Google Maps API key is required for the current OpenStreetMap map implementation.
- Map tiles require an internet connection.
- The standard OSM tile service is best-effort and has no availability SLA.
- The app must identify its tile requests, respect caching headers, and retain visible attribution.
- Do not bulk-download tiles, prefetch large areas, or offer offline-map downloads from the standard OSM tile server.

See [OpenStreetMap integration and tile policy](docs/openstreetmap-integration.md).

## Build the Android APK

From the repository root:

~~~powershell
.\scripts\build-android-release.ps1 -ApiUrl http://YOUR_PC_LAN_IP:8080
~~~

The helper builds the Flutter Android release APK and copies it to **SmartAid-V2.apk** in the repository root. Check the final script output for the generated artifact path.

The APK currently recorded in the repository is a **debug-signed demonstration build**, not a production-distribution package. It has not been verified as installed and launched on a physical Android device as part of the recorded laptop QA. Use a private release keystore and complete device testing before external distribution.

## Quality & verification

The results below are dated evidence from the project's reports. They describe specific environments; they are not a blanket production-readiness statement.

### Primary laptop QA — 5 December 2026

| Area | Recorded result |
|---|---|
| Angular unit tests | **25 / 25 passed** |
| Angular production build | **Succeeded** |
| Flutter static analysis | **No issues found** |
| Flutter tests | **97 / 97 passed** |
| Android release build | **Succeeded; debug-signed** |
| PostgreSQL-backed backend integration | **Blocked before assertions** because the local PostgreSQL service was stopped and the current Windows account could not start it |

The backend QA report records 102 test executions: the non-PostgreSQL tests passed, while five PostgreSQL-backed integration test contexts could not initialize because the test database service was unavailable. Those tests were guarded to **smartaid_test**; the live **smartaid** database was not used or changed.

<details>
  <summary><strong>Backend integration limitation and QA notes</strong></summary>

  - Three errors were reported in HealthcareWorkflowsPostgresIntegrationTest.
  - Two errors were reported in PostgresOutboxAndStompIntegrationTest.
  - The connection to 127.0.0.1:5432 was refused during Flyway initialization, before workflow assertions ran.
  - No live database reset, drop, truncation, or migration was performed.
  - The Angular build report also records a non-fatal initial-bundle budget warning and a Leaflet CommonJS optimization warning.
  - Android device installation, visual smoke testing, and foreground/background notification behavior remain unverified in the recorded laptop QA.

</details>

### Earlier isolated delivery verification — 4 December 2026

A separate verified delivery worktree recorded **102 / 102 backend tests passed**, **97 / 97 Flutter tests passed**, **25 / 25 Angular tests passed**, a successful Angular production build, and an HTTP 200 isolated backend health check.

That earlier result belongs to a separate worktree and test environment. It must not be confused with the primary-laptop PostgreSQL service limitation recorded on 5 December.

### Run checks locally

**Backend**

~~~powershell
cd backend
.\mvnw.cmd test
~~~

**Flutter**

~~~powershell
cd mobile
flutter analyze
flutter test
~~~

**Angular**

~~~powershell
cd web-dashboard
npm ci
npm test -- --watch=false
npm run build
~~~

**Four-tier end-to-end harness dry run**

Run from the repository root:

~~~powershell
.\scripts\test-e2e-all-tiers.ps1 -DryRun
~~~

A dry run validates the harness path; it is not a live full-stack end-to-end execution.

## Supported application roles

The backend defines nine application roles:

| Role | Application area |
|---|---|
| USER | Citizen experience |
| VOLUNTEER | Volunteer and responder workflows |
| EMS | EMS operations |
| HOSPITAL | Hospital-oriented workflows |
| ADMIN | Administrative operations |
| PHARMACIST | Pharmacy workflows |
| LAB_STAFF | Laboratory workflows |
| BLOOD_BANK_STAFF | Blood-bank workflows |
| DOCTOR | Doctor-oriented workflows |

These are application authorization roles. They do not establish external professional licensing or accreditation.

## Downloads and project reports

<p align="center">
  <a href="SmartAid-V2.apk"><img src="https://img.shields.io/badge/Android-Download%20SmartAid--V2.apk-16845B?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK"/></a>
  <a href="https://github.com/Mohamedtamer22/Smart-Aid/archive/refs/heads/main.zip"><img src="https://img.shields.io/badge/Source-Download%20ZIP-245B8F?style=for-the-badge&logo=github&logoColor=white" alt="Download source ZIP"/></a>
</p>

| Resource | Description |
|---|---|
| [SmartAid-V2.apk](SmartAid-V2.apk) | Android demonstration artifact tracked with Git LFS |
| [Final project report](final_report.md) | Detailed project report |
| [Master implementation report](SMARTAID_MASTER_IMPLEMENTATION_REPORT.md) | Current implementation overview |
| [Integration test report](SMARTAID_INTEGRATION_TEST_REPORT.md) | Integration and test evidence |
| [Final implementation report](SMARTAID_FINAL_IMPLEMENTATION_REPORT.md) | Implementation delivery record |
| [Final QA report](SMARTAID_FINAL_QA_REPORT.md) | Latest primary-project QA record |
| [Notification system report](SMARTAID_NOTIFICATION_SYSTEM_REPORT.md) | Notification architecture and synchronization |
| [Healthcare modules report](SMARTAID_HEALTHCARE_MODULES_REPORT.md) | Healthcare workflow scope |
| [Security and configuration report](SMARTAID_SECURITY_AND_CONFIGURATION_REPORT.md) | Security and environment notes |
| [Release report](SMARTAID_RELEASE_REPORT.md) | APK and release configuration notes |
| [Feature matrix](docs/implementation/FEATURE_MATRIX.md) | Feature scope and implementation status |
| [Feature traceability matrix](docs/agent/FEATURE_TRACEABILITY_MATRIX.md) | Feature traceability |
| [Implementation audit](docs/agent/IMPLEMENTATION_AUDIT.md) | Implementation audit notes |
| [Known issues and remediation tracker](docs/implementation/KNOWN_ISSUES.md) | Open findings recorded in the latest audit snapshot; verify status against the current code before treating an item as unresolved |

> [!WARNING]
> The APK is a local demonstration build and is debug-signed. Before relying on the GitHub-hosted binary, reconcile its Git LFS object hash with the SHA-256 value in the [Final APK Report](docs/implementation/FINAL_APK_REPORT.md). Do not treat the artifact as production-ready or as a verified deployment package.

## Security, privacy, and responsible use

- Never commit .env, passwords, JWT secrets, API keys, tokens, or private credentials.
- Use fictional data in demonstrations and automated tests.
- Do not put real patient or emergency records into the repository.
- Restrict development services to trusted local devices and networks.
- Use HTTPS and production-grade secret management before deployment beyond local development.
- Enforce authorization on the backend and minimize exposure of personal or medical information.
- Keep recommendations explainable and subject to authorized human review.

## Current limitations

Smart Aid is a controlled research and software prototype, not a production emergency-response service.

- It does not dispatch official EMS, police, fire, or other national emergency services.
- It does not provide autonomous medical diagnosis or clinically validated triage.
- It does not guarantee that a volunteer accepts a mission or reaches an incident.
- Hospital capacity, congestion, and healthcare-resource data may be local or seeded demonstration records.
- Travel-time values are estimates, not verified live traffic or guaranteed ETAs.
- Offline request queueing does not notify responders until synchronization succeeds.
- External provider feeds, production push credentials, and production map/routing services require separate configuration and validation.
- Real-world deployment would require security, privacy, regulatory, clinical-governance, data-source, operational, and field-evaluation work.

## Contributing

Contributions should preserve the existing architecture and the project's safety boundaries.

1. Create a focused branch from the current default branch.
2. Inspect the existing implementation before changing it.
3. Preserve unrelated user work and repository history.
4. Keep secrets and real personal or medical data out of commits.
5. Add or update tests for the affected workflow.
6. Update API, architecture, security, and verification documentation.
7. Report exactly which checks were run and which could not run.

## Team

<p align="center">
  <img src="Smart%20Aid.png" alt="Smart Aid project logo" width="180"/>
</p>

<p align="center">
  <strong>TEAM FIRSTLINE</strong><br/>
  <em>SMART AID — The Right Help. At The Right Time.</em>
</p>

<p align="center">
  <sub>Built with a focus on responsible technology, connected workflows, and human-centered emergency coordination.</sub>
</p>
