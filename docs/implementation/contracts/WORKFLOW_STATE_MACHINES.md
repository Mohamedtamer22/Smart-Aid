# Workflow state machines

Derived from the enums at `main` `17eb39a` (READ-ONLY).

## Incident (`IncidentStatus.allowedNext`)

| From | Allowed next |
|---|---|
| NEW | SEARCHING, CANCELLED |
| SEARCHING | RESPONDER_ASSIGNED, EMS_ASSIGNED, AMBULANCE_ASSIGNED, CANCELLED |
| RESPONDER_ASSIGNED | EMS_ASSIGNED, AMBULANCE_ASSIGNED, CANCELLED |
| EMS_ASSIGNED | AMBULANCE_ASSIGNED, HOSPITAL_SELECTED, CANCELLED |
| AMBULANCE_ASSIGNED | IN_TRANSIT, HOSPITAL_SELECTED, CANCELLED |
| IN_TRANSIT | HOSPITAL_SELECTED, AT_HOSPITAL, CANCELLED |
| HOSPITAL_SELECTED | AT_HOSPITAL, CANCELLED |
| AT_HOSPITAL | RESOLVED |
| RESOLVED, CANCELLED | (final) |

Who may change state: coordinators (EMS/ADMIN) any allowed transition; the reporter only to CANCELLED, and only from NEW or SEARCHING. `assignResponder` requires SEARCHING. Each transition is recorded in `incident_status_history`.

## Volunteer mission (`MissionStatus`)

ACCEPTED -> ARRIVED or CANCELLED; ARRIVED -> COMPLETED or CANCELLED. COMPLETED and CANCELLED are final. "Active" mission = ACCEPTED or ARRIVED.

## Notes
- The directive's notification events map onto these transitions (e.g. VOLUNTEER_ACCEPTED on mission accept, INCIDENT_STATUS_CHANGED on any incident transition); the emission layer is not built - see `NOTIFICATION_ROUTING.md`.
- Blood/pharmacy/lab workflows (V8 tables) have status columns but no single enum machine like the two above; document them as they are wired into the notification system.
