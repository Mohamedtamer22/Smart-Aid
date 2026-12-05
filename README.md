<p align="center">
  <img src="docs/assets/smartaid-hero.svg" alt="Smart Aid — The Right Help. At The Right Time." width="100%" />
</p>

<p align="center">
  <img src="docs/assets/smartaid-pulse.gif" alt="Animated heartbeat line" width="72%" />
</p>

<p align="center">
  <strong>TEAM FIRSTLINE</strong> &nbsp;·&nbsp; Emergency Response Coordination &amp; Healthcare Support
</p>

<p align="center">
  <img src="https://img.shields.io/badge/STATUS-RESEARCH%20PROTOTYPE-173B63?style=for-the-badge" alt="Research prototype"/>
  <img src="https://img.shields.io/badge/JAVA-21-ED8B00?style=for-the-badge&logo=openjdk&logoColor=white" alt="Java 21"/>
  <img src="https://img.shields.io/badge/SPRING%20BOOT-3.5.7-6DB33F?style=for-the-badge&logo=springboot&logoColor=white" alt="Spring Boot 3.5.7"/>
  <img src="https://img.shields.io/badge/FLUTTER-3.44.8-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter 3.44.8"/>
  <img src="https://img.shields.io/badge/ANGULAR-21-DD0031?style=for-the-badge&logo=angular&logoColor=white" alt="Angular 21"/>
  <img src="https://img.shields.io/badge/POSTGRESQL-18-4169E1?style=for-the-badge&logo=postgresql&logoColor=white" alt="PostgreSQL 18"/>
</p>

<p align="center">
  <a href="#overview">Overview</a> &nbsp;·&nbsp;
  <a href="#the-platform">Platform</a> &nbsp;·&nbsp;
  <a href="#architecture">Architecture</a> &nbsp;·&nbsp;
  <a href="#get-started">Get Started</a> &nbsp;·&nbsp;
  <a href="#quality-and-verification">QA</a> &nbsp;·&nbsp;
  <a href="#documentation">Documentation</a>
</p>

---

> [!IMPORTANT]
> **Research prototype — not an emergency service**
>
> Smart Aid is a human-in-the-loop software prototype for emergency coordination and healthcare-support workflows. It is **not** an official emergency dispatch authority, certified medical device, diagnostic system, or replacement for official emergency numbers, licensed clinicians, or authorized emergency services.
>
> The prototype does not guarantee responder availability, ambulance dispatch, hospital capacity, transport, or treatment. Triage and hospital recommendations are decision-support features only. Demonstration accounts, incidents, and resource records are fictional or locally maintained unless independently verified by an authorized source. Never rely on this prototype as the sole basis for a real emergency or clinical decision.

## Overview

**Smart Aid** explores how a connected software platform can help organize the information and people involved in an emergency workflow.

A citizen can submit a **manual SOS** request. The platform records the incident and its reported location, applies documented rules to user-reported indicators, identifies potentially eligible responders, and gives authorized EMS personnel a workspace for incident coordination and explainable hospital comparisons.

The system brings four technical layers together:

| Layer | Application | Responsibility |
|---|---|---|
| Mobile | Flutter | Citizen, volunteer, and mobile operational workflows |
| Web | Angular 21 | Emergency Command Center and organization portals |
| Backend | Spring Boot 3.5.7 | API, identity, access control, business logic, and supported real-time events |
| Data | PostgreSQL 18 + PostGIS | Persistent application data and geospatial operations |

The guiding principle is simple:

<p align="center">
  <strong>Better coordination through technology. Critical decisions remain with authorized humans.</strong>
</p>

## The platform

### Emergency workflow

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

    classDef intake fill:#E8F4FF,stroke:#2477B8,color:#12324A
    classDef support fill:#EAF8F0,stroke:#23865A,color:#143C2A
    classDef human fill:#FFF1F2,stroke:#D83B55,color:#5A1724
    class A,B,C intake
    class D,E,H support
    class F,G,I human
~~~

### Mobile experience

The Flutter application brings together citizen and responder-facing workflows:

- Manual SOS initiation with location capture and server confirmation.
- Incident history, details, and status timeline.
- Optional structured check-in using user-reported information.
- Personal medical profile and emergency-contact workflows with access controls.
- In-app notification inbox and incident updates.
- English and Arabic localization, including right-to-left layouts.
- Offline safety content and a local queue for requests awaiting connectivity.

**Offline boundary:** a request queued while the device is disconnected cannot alert responders until connectivity returns and synchronization succeeds.

### Volunteer and first-responder workspace

- Readiness, availability, skills, certification information, and location updates.
- Nearby incident visibility controlled by server-side eligibility rules.
- Responder ranking using operational factors such as proximity, estimated travel, skills, certification validity, and availability.
- Mission acceptance with concurrency protection.
- Auditable mission-status progression.
- Multi-responder coordination for supported response roles.
- Training modules and quizzes.

Training completion is an internal application record, not an externally accredited qualification.

### EMS Emergency Command Center

The Angular dashboard provides an operational workspace for authorized EMS personnel:

- Centralized incident queue and lifecycle views.
- Authorized incident-status transitions and history.
- Volunteer and ambulance coordination surfaces.
- Explainable Smart ER hospital comparisons.
- Human confirmation or override of a suggested destination.
- Medical handover and disaster-management workflows backed by configured platform data.
- Map and resource-oriented views.

The Command Center does not directly dispatch national emergency services.

### Healthcare and organization workflows

The repository contains workflow modules for hospitals, AED devices, pharmacies, laboratories, blood banks, medical providers, and medical delivery.

Integration maturity varies between modules. Locally maintained records and seeded fixtures are not equivalent to verified live feeds from external healthcare providers. External connections must be configured and independently validated before any real-world use.

## Decision-support engines

The current prototype uses **documented, deterministic logic** for its decision-support workflows. The structured triage component is rule-based; it is not an AI/ML diagnostic model.

| Component | What it does | Important boundary |
|---|---|---|
| Structured triage | Applies documented rules to user-reported emergency indicators and suggests a preliminary priority category. | Not a diagnosis; no clinically validated accuracy claim. |
| Smart Dispatch | Filters and ranks eligible responders using operational suitability factors. | Depends on the quality and freshness of local data; does not guarantee acceptance or arrival. |
| Smart ER | Compares eligible hospital candidates using estimated travel time, critical-care capability, specialty alignment, and reported congestion. | Uses stored/local resource data, not verified live hospital feeds. EMS retains destination authority. |

### Smart ER scoring model

| Factor | Weight |
|---|---:|
| Estimated travel-time score | 30% |
| Critical-care capability | 30% |
| Specialty alignment | 25% |
| Reported congestion | 15% |
| **Total** | **100%** |

Recommendations expose their contributing factors so an authorized operator can review or override the ranking. Travel values are estimates, not live traffic measurements or guaranteed arrival times.

## Architecture

Smart Aid uses a **modular monolith** backend. Flutter and Angular communicate with the backend API; neither client connects directly to PostgreSQL.

~~~mermaid
flowchart TB
    subgraph CLIENTS["Client applications"]
        MOB["Flutter mobile<br/>Citizen · Volunteer · EMS"]
        WEB["Angular 21<br/>Emergency Command Center · Portals"]
    end

    subgraph SERVER["Spring Boot 3.5.7 · Java 21"]
        API["REST API"]
        AUTH["Identity · JWT · RBAC"]
        INCIDENTS["Incident intake · Lifecycle · Audit"]
        DISPATCH["Structured triage · Smart Dispatch"]
        ER["Smart ER · EMS workflows"]
        HEALTH["Healthcare · Resources · Notifications"]
        REALTIME["STOMP / WebSocket"]
        API --> AUTH
        API --> INCIDENTS
        API --> DISPATCH
        API --> ER
        API --> HEALTH
        API <--> REALTIME
    end

    DB[("PostgreSQL 18<br/>+ PostGIS")]
    MIG["Flyway migrations<br/>V1–V10"]

    MOB -->|"REST / supported STOMP events"| API
    WEB -->|"REST / supported real-time updates"| API
    API -->|"JPA / SQL"| DB
    MIG --> DB
~~~

### Technology stack

| Area | Technologies |
|---|---|
| Mobile | Flutter 3.44.8, Dart 3.12.2, Riverpod, Dio, Flutter Secure Storage, Geolocator |
| Mobile maps | flutter_map, latlong2, OpenStreetMap raster tiles |
| Web | Angular 21.2, TypeScript, RxJS, Leaflet |
| Backend | Java 21, Spring Boot 3.5.7, Spring Security, Spring Data JPA, Bean Validation, WebSocket/STOMP, Actuator, Springdoc OpenAPI |
| Database | PostgreSQL 18, PostGIS, Flyway migrations V1–V10 |
| Build and tooling | Maven Wrapper, Flutter tooling, npm, PowerShell, Git, Git LFS |
| Automated tests | JUnit 5, Spring Boot Test, Flutter Test, Angular/Vitest |

### Repository layout

~~~text
Smart-Aid/
├── backend/                  # Spring Boot API, services, tests, migrations
├── mobile/                   # Flutter application
├── web-dashboard/            # Angular ECC and organization portals
├── database/                 # PostgreSQL bootstrap scripts
├── scripts/                  # Windows setup, launch, build, and QA helpers
├── docs/
│   ├── assets/                # Brand, hero, and README visual assets
│   ├── agent/                 # Audits and feature traceability
│   └── implementation/        # QA, APK, feature, and integration reports
├── SMARTAID_*_REPORT.md       # Implementation and verification reports
├── SmartAid-V2.apk            # Android demonstration artifact (Git LFS)
├── final_report.md            # Detailed project report
├── .env.example               # Local environment template
└── README.md
~~~

## Get started

The primary documented development workflow is **native Windows 10/11**. Docker is not required by the current setup.

### Prerequisites

| Tool | Requirement |
|---|---|
| Git + Git LFS | Required for the complete repository and large tracked artifacts |
| Java JDK | 21 or later |
| PostgreSQL | 18 |
| PostGIS | Compatible extension for PostgreSQL 18 |
| Flutter | 3.44.8 toolchain |
| Dart | 3.12.2 toolchain |
| Android Studio + Android SDK | Android builds and emulator |
| Node.js + npm | Angular dashboard |
| PowerShell | Windows setup and launch scripts |

The repository contains large Git LFS objects, including APKs and generated build artifacts. A full clone may require several gigabytes of free disk space.

### 1. Clone the repository

~~~powershell
git lfs install
git clone https://github.com/Mohamedtamer22/Smart-Aid.git
cd Smart-Aid
git lfs pull
~~~

### 2. Create the local database

1. Open **database/bootstrap.sql**.
2. Replace the example password with a strong, unique local password.
3. Execute the script in pgAdmin Query Tool while connected as a PostgreSQL administrator.
4. Confirm that the **smartaid** database and **smartaid_user** role exist.
5. Confirm that PostGIS and pgcrypto are available.

Flyway applies the versioned schema migrations when the backend starts. Do not manually change the schema to bypass migration history.

**Windows PostgreSQL note:** the supplied PostgreSQL helper expects the standard PostgreSQL 18 installation path at **C:\Program Files\PostgreSQL\18**. If PostgreSQL is installed elsewhere, start the correct service manually or adjust the local helper path before using the one-click launcher.

### 3. Configure the environment

Create the local environment file:

~~~powershell
Copy-Item .env.example .env
~~~

Set at least:

- **DB_PASSWORD** — the password configured in database/bootstrap.sql.
- **JWT_SECRET** — a cryptographically random secret of at least 32 bytes.
- **CORS_ALLOWED_ORIGINS** — add the exact trusted Angular origin when accessing the dashboard over a LAN.

Keep **.env** private. Never commit credentials, JWT secrets, API keys, tokens, or real patient/emergency data.

### 4. Start the complete platform

From the repository root:

~~~powershell
.\scripts\run-all.ps1
~~~

Or double-click **START_SMART_AID.bat**.

The unified launcher checks or starts PostgreSQL, starts the Spring Boot API, waits for the backend health endpoint, and starts the Angular dashboard. It opts into the fictional local demonstration seed for presentation workflows.

| Service | Local address |
|---|---|
| Angular Emergency Command Center | http://localhost:4200 |
| Backend health | http://localhost:8080/actuator/health |
| Swagger / OpenAPI | http://localhost:8080/swagger-ui/index.html |
| Backend API | http://localhost:8080 |

Keep the launcher processes running while using the applications.

### 5. Run Flutter on a phone or emulator

Open a second PowerShell terminal:

~~~powershell
Set-Location .\mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
~~~

Choose the API address for the target device:

| Target | API base URL |
|---|---|
| Android Emulator | http://10.0.2.2:8080 |
| Windows / local browser | http://localhost:8080 |
| Physical Android phone | http://YOUR_PC_LAN_IP:8080 |

For a physical phone:

1. Connect the phone and development computer to the same trusted Wi-Fi network.
2. Use the computer's reachable LAN IPv4 address instead of 10.0.2.2.
3. Allow the required local development connection through Windows Firewall.
4. Add the dashboard's exact LAN origin to CORS_ALLOWED_ORIGINS if opening Angular from another device.
5. Do not expose the development API directly to the public internet.

The mobile app also provides a server-configuration control for changing API_BASE_URL at runtime.

### 6. Run the Angular dashboard manually (optional)

If you did not use the unified launcher:

~~~powershell
Set-Location .\web-dashboard
npm ci
npm start -- --host 0.0.0.0 --port 4200
~~~

Open **http://localhost:4200**. Keep PostgreSQL and the backend running for API-connected features.

## Maps and OpenStreetMap

The current Flutter map uses **flutter_map + OpenStreetMap** standard raster tiles. A Google Maps API key is **not required** for this implementation.

- Map tiles require an internet connection.
- Keep visible OpenStreetMap contributor attribution.
- Respect the tile server's caching headers and usage policy.
- Do not bulk-download, scrape, or prefetch large tile areas from the standard OSM tile service.
- The standard tile service is best-effort and does not provide an availability SLA.

See [OpenStreetMap integration and tile policy](docs/openstreetmap-integration.md). The former [Google Maps guide](docs/google-maps-integration.md) is retained as historical reference and is not the current mobile map setup.

## Build the Android APK

From the repository root:

~~~powershell
.\scripts\build-android-release.ps1 -ApiUrl http://YOUR_PC_LAN_IP:8080
~~~

The helper builds the Flutter Android release-mode APK and copies it to **SmartAid-V2.apk** in the repository root.

> [!WARNING]
> The recorded APK is a **debug-signed demonstration build**, not a production-distribution package. It was not installed and launched on a physical device in the recorded laptop QA. External distribution requires a private release keystore and physical-device verification.

## Quality and verification

Verification results below are tied to their original date and environment. They must not be interpreted as a blanket production-readiness claim.

### Primary laptop QA — 5 December 2026

| Area | Recorded result |
|---|---|
| Angular unit tests | **25 / 25 passed** |
| Angular production build | **Succeeded** |
| Flutter static analysis | **No issues found** |
| Flutter tests | **97 / 97 passed** |
| Fresh Android release build | **Succeeded; debug-signed** |
| Backend test execution | **102 executed; 0 assertion failures; 5 integration-context errors** |

The five backend errors were in the PostgreSQL-backed workflow and outbox/STOMP integration contexts. PostgreSQL on 127.0.0.1:5432 was stopped and the current Windows account could not start the service. The contexts failed during Flyway initialization, before their workflow assertions ran.

The tests were guarded to the isolated **smartaid_test** database. The live **smartaid** database was not reset, dropped, truncated, migrated manually, or used as an integration-test target.

Additional manual-verification limits:

- No physical Android device or local AVD was available; APK installation/launch remains unverified.
- Foreground/background notification behavior and device location permissions remain pending physical-device checks.
- Live FCM credentials, live routing services, and external healthcare-provider feeds were not configured or claimed as tested.
- Angular production build reported non-fatal initial-bundle budget and Leaflet CommonJS warnings.

See [Final Laptop QA Report](docs/implementation/FINAL_LAPTOP_QA_REPORT.md), [Final Laptop Integration Report](docs/implementation/FINAL_LAPTOP_INTEGRATION_REPORT.md), and [Final APK Report](docs/implementation/FINAL_APK_REPORT.md).

### Earlier isolated verification — 4 December 2026

A separate verified delivery worktree recorded:

- Spring Boot test suite: **102 / 102 passed**.
- Flutter analysis: **no issues found**.
- Flutter tests: **97 / 97 passed**.
- Angular tests: **25 / 25 passed**.
- Angular production build: **completed successfully**.
- Isolated backend health check: **HTTP 200 — UP**.

This was a separate worktree and test environment. It does not remove the PostgreSQL service limitation recorded on the primary laptop the following day. See the reports under [verified delivery — 4 December 2026](docs/implementation/verified-delivery-2026-12-04/).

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

These are application authorization roles; they do not establish external professional licensing or accreditation.

## Downloads and project resources

<p align="center">
  <a href="SmartAid-V2.apk"><img src="https://img.shields.io/badge/ANDROID-Download%20Demo%20APK-16845B?style=for-the-badge&logo=android&logoColor=white" alt="Download Android APK"/></a>
  <a href="https://github.com/Mohamedtamer22/Smart-Aid/archive/refs/heads/main.zip"><img src="https://img.shields.io/badge/SOURCE-Download%20ZIP-245B8F?style=for-the-badge&logo=github&logoColor=white" alt="Download source ZIP"/></a>
</p>

| Resource | Description |
|---|---|
| [SmartAid-V2.apk](SmartAid-V2.apk) | Android demonstration artifact (Git LFS) |
| [Final project report](final_report.md) | Detailed project report |
| [Master implementation report](SMARTAID_MASTER_IMPLEMENTATION_REPORT.md) | Implementation and integration overview |
| [Final implementation report](SMARTAID_FINAL_IMPLEMENTATION_REPORT.md) | Primary-project delivery notes |
| [Final QA report](SMARTAID_FINAL_QA_REPORT.md) | Separate isolated-delivery QA report |
| [Integration test report](SMARTAID_INTEGRATION_TEST_REPORT.md) | Integration verification evidence |
| [Notification system report](SMARTAID_NOTIFICATION_SYSTEM_REPORT.md) | Notification routing and synchronization |
| [Healthcare modules report](SMARTAID_HEALTHCARE_MODULES_REPORT.md) | Healthcare workflow scope |
| [Security and configuration report](SMARTAID_SECURITY_AND_CONFIGURATION_REPORT.md) | Security and environment notes |
| [Release report](SMARTAID_RELEASE_REPORT.md) | APK build and signing record |
| [Feature matrix](docs/implementation/FEATURE_MATRIX.md) | Feature implementation status and remaining gaps |
| [Feature traceability matrix](docs/agent/FEATURE_TRACEABILITY_MATRIX.md) | Feature-to-evidence mapping |
| [Implementation audit](docs/agent/IMPLEMENTATION_AUDIT.md) | Repository audit findings |
| [Known issues tracker](docs/implementation/KNOWN_ISSUES.md) | Recorded open findings; dated audit snapshot |

> [!NOTE]
> The feature matrix and known-issues tracker are dated audit snapshots. Check their dates and compare them with the current source before treating an item as the present state.

## Security, privacy, and responsible use

- Never commit .env, passwords, JWT secrets, API keys, tokens, or private credentials.
- Use fictional information for demonstrations and automated tests.
- Do not store real patient or emergency records in the repository.
- Restrict development services to trusted local devices and networks.
- Use HTTPS and production-grade secret management before deployment beyond local development.
- Enforce access control on the backend and minimize exposure of personal or medical information.
- Keep recommendations explainable and subject to authorized human review.

## Current limitations

Smart Aid is a controlled research and software prototype, not a production emergency-response service.

- No direct dispatch integration with official EMS, police, fire, or national emergency services.
- No autonomous medical diagnosis or clinically validated triage.
- No guarantee that a responder accepts a mission or reaches an incident.
- Hospital capacity, congestion, and healthcare-resource data may be local or seeded demonstration records.
- Travel-time values are estimates, not verified live traffic or guaranteed ETAs.
- Offline request queueing does not notify responders until synchronization succeeds.
- External provider feeds, production push credentials, and production-grade map/routing services require separate configuration and validation.
- Real-world deployment would require security, privacy, regulatory, clinical-governance, verified-data, operational-agreement, and supervised field-evaluation work.

## Contributing

Contributions should preserve the existing architecture and the project's safety boundaries.

1. Create a focused branch from the current default branch.
2. Inspect the existing implementation before changing it.
3. Preserve unrelated user work and repository history.
4. Keep secrets and real personal or medical data out of commits.
5. Add or update tests for the affected workflow.
6. Update API, architecture, security, and verification documentation.
7. Report exactly which checks were run and which could not run.

---

<p align="center">
  <img src="docs/assets/smartaid-brand-mark.svg" alt="Smart Aid emblem" width="88"/>
</p>

<p align="center">
  <strong>SMART AID</strong><br/>
  <em>The Right Help. At The Right Time.</em><br/>
  <sub>Built by Team FirstLine · Responsible technology · Human-centered coordination</sub>
</p>
