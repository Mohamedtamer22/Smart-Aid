package com.smartaid.platform.incident;

import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.DispatchProperties;
import com.smartaid.platform.disaster.DisasterModeState;
import com.smartaid.platform.healthcare.MedicalHandover;
import com.smartaid.platform.healthcare.MedicalProvider;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.notification.NotificationCategory;
import com.smartaid.platform.notification.NotificationDispatchRequest;
import com.smartaid.platform.notification.NotificationDtos;
import com.smartaid.platform.notification.NotificationOrchestratorService;
import com.smartaid.platform.notification.NotificationPriority;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import com.smartaid.platform.volunteer.SmartDispatchService;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import com.smartaid.platform.volunteer.VolunteerSkillRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.stereotype.Service;

/**
 * Coordinates canonical emergency and disaster notification fan-outs (#1-#16)
 * and STOMP topic broadcasts via NotificationOrchestratorService.
 */
@Service
public class EmergencyNotificationService {
    private static final List<MissionStatus> ACTIVE_MISSIONS = List.of(MissionStatus.ACCEPTED, MissionStatus.ARRIVED);

    private final NotificationOrchestratorService orchestrator;
    private final UserAccountRepository users;
    private final EmergencyResponseRepository responses;
    private final VolunteerProfileRepository volunteerProfiles;
    private final VolunteerCertificationRepository certifications;
    private final VolunteerSkillRepository volunteerSkills;
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;
    private final MedicalProviderRepository medicalProviders;
    private final DispatchProperties dispatchProperties;

    public EmergencyNotificationService(
            NotificationOrchestratorService orchestrator,
            UserAccountRepository users,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository volunteerProfiles,
            VolunteerCertificationRepository certifications,
            VolunteerSkillRepository volunteerSkills,
            HospitalPartnerRequestRepository hospitalPartnerRequests,
            MedicalProviderRepository medicalProviders,
            DispatchProperties dispatchProperties
    ) {
        this.orchestrator = orchestrator;
        this.users = users;
        this.responses = responses;
        this.volunteerProfiles = volunteerProfiles;
        this.certifications = certifications;
        this.volunteerSkills = volunteerSkills;
        this.hospitalPartnerRequests = hospitalPartnerRequests;
        this.medicalProviders = medicalProviders;
        this.dispatchProperties = dispatchProperties;
    }

    // Event #1 (SOS_CREATED) + Event #4 (VOLUNTEER_MATCHED)
    public void notifySosCreated(Incident incident, UUID reporterId) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        String emergencyCode = incident.getEmergencyType() != null ? incident.getEmergencyType().getCode() : "MEDICAL";
        int responderCount = activeResponderCount(incidentId);

        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        if (reporterId != null) {
            recipients.add(new NotificationDispatchRequest.RecipientSpec(
                    reporterId,
                    "Emergency SOS Submitted",
                    "Your " + emergencyCode + " emergency request is active and searching for responders.",
                    "/emergencies/" + incidentId,
                    true,
                    true
            ));
        }
        for (UUID coordinatorId : enabledUsersWithRoles(List.of("EMS", "ADMIN"))) {
            if (!coordinatorId.equals(reporterId)) {
                recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        coordinatorId, "/ecc?incident=" + incidentId, true));
            }
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = List.of(
                new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("SOS_CREATED", incident, responderCount)
                )
        );

        orchestrator.dispatch(new NotificationDispatchRequest(
                "SOS_CREATED:" + incidentId + ":v1",
                "SOS_CREATED",
                NotificationType.EMERGENCY_ALERT,
                NotificationCategory.EMERGENCY,
                NotificationPriority.CRITICAL,
                "INCIDENT",
                incidentId,
                reporterId,
                "New Emergency SOS (" + emergencyCode + ")",
                "Critical emergency alert at reported coordinates. Open ECC to coordinate dispatch.",
                "/emergencies/" + incidentId,
                Map.of("emergencyType", emergencyCode, "priority", incident.getPriority()),
                recipients,
                broadcasts
        ));

        // Event #4: Targeted eligible nearby volunteers
        List<UUID> matchedVolunteers = findEligibleNearbyVolunteerIds(incident, reporterId);
        if (!matchedVolunteers.isEmpty()) {
            List<NotificationDispatchRequest.RecipientSpec> volunteerRecipients = matchedVolunteers.stream()
                    .map(vid -> NotificationDispatchRequest.RecipientSpec.withActionRoute(vid, "/volunteer/nearby", true))
                    .toList();
            orchestrator.dispatch(new NotificationDispatchRequest(
                    "VOLUNTEER_MATCHED:" + incidentId + ":v1",
                    "VOLUNTEER_MATCHED",
                    NotificationType.EMERGENCY_ALERT,
                    NotificationCategory.EMERGENCY,
                    NotificationPriority.CRITICAL,
                    "INCIDENT",
                    incidentId,
                    reporterId,
                    "Nearby Emergency Needs Responder",
                    "A nearby " + emergencyCode + " emergency matches your verified skills.",
                    "/volunteer/nearby",
                    Map.of("emergencyType", emergencyCode, "priority", incident.getPriority()),
                    volunteerRecipients,
                    List.of()
            ));
        }
    }

    // Event #2 (SOS_UPDATED)
    public void notifySosUpdated(Incident incident, UUID actorId, String triageTag) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(assignedResponderIds(incidentId));
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::inAppAndWebsocket)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "SOS_UPDATED:" + incidentId + ":" + triageTag + ":" + Instant.now().toEpochMilli(),
                "SOS_UPDATED",
                NotificationType.STATUS_CHANGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Emergency Triage Updated",
                "Emergency triage classification updated to " + triageTag + ".",
                "/emergencies/" + incidentId,
                Map.of("triageTag", triageTag),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("SOS_UPDATED", incident, activeResponderCount(incidentId))
                ))
        ));
    }

    // Event #3 (SOS_CANCELLED)
    public void notifySosCancelled(Incident incident, UUID actorId) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null && (actorId == null || !actorId.equals(incident.getReporterId()))) {
            targets.add(incident.getReporterId());
        }
        targets.addAll(assignedResponderIds(incidentId));
        targets.addAll(hospitalStaffIds(incident.getAssignedHospitalId()));
        if (incident.getAssignedDoctorId() != null) targets.add(incident.getAssignedDoctorId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("SOS_CANCELLED", incident, activeResponderCount(incidentId))
        ));
        addHospitalPortalBroadcast(broadcasts, incident.getAssignedHospitalId(), "SOS_CANCELLED", "INCIDENT", incidentId, "Assigned emergency was cancelled");
        addDoctorPortalBroadcast(broadcasts, incident.getAssignedDoctorId(), "SOS_CANCELLED", "INCIDENT", incidentId, "Assigned emergency was cancelled");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "SOS_CANCELLED:" + incidentId + ":v1",
                "SOS_CANCELLED",
                NotificationType.STATUS_CHANGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Emergency Cancelled",
                "Emergency request has been cancelled.",
                "/emergencies/" + incidentId,
                Map.of("status", IncidentStatus.CANCELLED.name()),
                recipients,
                broadcasts
        ));
    }

    // Event #5 (VOLUNTEER_ACCEPTED)
    public void notifyVolunteerAccepted(Incident incident, UUID actorId, Collection<UUID> assignedVolunteerIds) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));
        if (assignedVolunteerIds != null) targets.addAll(assignedVolunteerIds);

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "VOLUNTEER_ACCEPTED:" + incidentId + ":" + Instant.now().toEpochMilli(),
                "VOLUNTEER_ACCEPTED",
                NotificationType.INCIDENT_ACCEPTED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Responder En Route",
                "A verified volunteer responder is assigned and responding to the emergency.",
                "/emergencies/" + incidentId,
                Map.of("status", incident.getStatus().name()),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("VOLUNTEER_ACCEPTED", incident, activeResponderCount(incidentId))
                ))
        ));
    }

    // Event #6 (VOLUNTEER_ARRIVED)
    public void notifyVolunteerArrived(Incident incident, UUID arrivedVolunteerId) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));
        for (UUID rid : activeResponderIds(incidentId)) {
            if (!rid.equals(arrivedVolunteerId)) {
                targets.add(rid);
            }
        }

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "VOLUNTEER_ARRIVED:" + incidentId + ":" + arrivedVolunteerId + ":" + Instant.now().toEpochMilli(),
                "VOLUNTEER_ARRIVED",
                NotificationType.RESPONDER_ASSIGNED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                arrivedVolunteerId,
                "Responder Arrived on Scene",
                "A verified responder has arrived at the emergency scene.",
                "/emergencies/" + incidentId,
                Map.of("missionStatus", "ARRIVED"),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("VOLUNTEER_ARRIVED", incident, activeResponderCount(incidentId))
                ))
        ));
    }

    // Event #7 (VOLUNTEER_COMPLETED)
    public void notifyVolunteerCompleted(Incident incident, UUID volunteerId, MissionStatus status) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::inAppAndWebsocket)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "VOLUNTEER_COMPLETED:" + incidentId + ":" + volunteerId + ":" + status.name() + ":" + Instant.now().toEpochMilli(),
                "VOLUNTEER_COMPLETED",
                NotificationType.STATUS_CHANGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.NORMAL,
                "INCIDENT",
                incidentId,
                volunteerId,
                "Responder Mission " + status.name(),
                "A responder updated their mission status to " + status.name() + ".",
                "/emergencies/" + incidentId,
                Map.of("missionStatus", status.name()),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("VOLUNTEER_COMPLETED", incident, activeResponderCount(incidentId))
                ))
        ));
    }

    // Event #8 (EMS_ASSIGNED)
    public void notifyEmsAssigned(Incident incident, UUID emsUserId) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(assignedResponderIds(incidentId));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "EMS_ASSIGNED:" + incidentId + ":v1",
                "EMS_ASSIGNED",
                NotificationType.EMS_ASSIGNED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                emsUserId,
                "EMS Coordinator Assigned",
                "Emergency Medical Services coordination is now active on this incident.",
                "/emergencies/" + incidentId,
                Map.of("status", incident.getStatus().name()),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/ecc/incidents",
                        eccEnvelope("EMS_ASSIGNED", incident, activeResponderCount(incidentId))
                ))
        ));
    }

    // Event #9 (AMBULANCE_ASSIGNED)
    public void notifyAmbulanceAssigned(Incident incident, UUID actorId, String callSign, int etaMinutes) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(assignedResponderIds(incidentId));
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));
        targets.addAll(hospitalStaffIds(incident.getAssignedHospitalId()));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("AMBULANCE_ASSIGNED", incident, activeResponderCount(incidentId))
        ));
        addHospitalPortalBroadcast(broadcasts, incident.getAssignedHospitalId(), "AMBULANCE_ASSIGNED",
                "INCIDENT", incidentId, "Ambulance " + callSign + " assigned (ETA ~" + etaMinutes + " min)");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "AMBULANCE_ASSIGNED:" + incidentId + ":" + incident.getAssignedAmbulanceId() + ":" + Instant.now().toEpochMilli(),
                "AMBULANCE_ASSIGNED",
                NotificationType.AMBULANCE_ASSIGNED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Ambulance Dispatched (" + callSign + ")",
                "Ambulance " + callSign + " has been assigned (estimated ETA ~" + etaMinutes + " min).",
                "/emergencies/" + incidentId,
                Map.of("callSign", callSign, "etaMinutes", etaMinutes),
                recipients,
                broadcasts
        ));
    }

    // Event #10 (HOSPITAL_ASSIGNED)
    public void notifyHospitalAssigned(Incident incident, UUID actorId, UUID hospitalId, String hospitalName, int etaMinutes) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        for (UUID staffId : hospitalStaffIds(hospitalId)) {
            recipients.add(new NotificationDispatchRequest.RecipientSpec(
                    staffId,
                    "Incoming Emergency Case",
                    "An incoming emergency case has been routed to " + hospitalName + " (ETA ~" + etaMinutes + " min).",
                    "/portals/hospital?incident=" + incidentId,
                    true,
                    true
            ));
        }
        if (incident.getReporterId() != null) {
            recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                    incident.getReporterId(), "/emergencies/" + incidentId, true));
        }
        for (UUID responderId : assignedResponderIds(incidentId)) {
            recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                    responderId, "/emergencies/" + incidentId, true));
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("HOSPITAL_ASSIGNED", incident, activeResponderCount(incidentId))
        ));
        addHospitalPortalBroadcast(broadcasts, hospitalId, "HOSPITAL_ASSIGNED",
                "INCIDENT", incidentId, "Incoming emergency case routed (ETA ~" + etaMinutes + " min)");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "HOSPITAL_ASSIGNED:" + incidentId + ":" + hospitalId + ":" + Instant.now().toEpochMilli(),
                "HOSPITAL_ASSIGNED",
                NotificationType.HOSPITAL_RECOMMENDED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Receiving Hospital Selected",
                "Destination hospital " + hospitalName + " selected (estimated ETA ~" + etaMinutes + " min).",
                "/emergencies/" + incidentId,
                Map.of("hospitalId", hospitalId.toString(), "hospitalName", hospitalName, "etaMinutes", etaMinutes),
                recipients,
                broadcasts
        ));
    }

    // Event #11 (DOCTOR_ASSIGNED)
    public void notifyDoctorAssigned(Incident incident, UUID actorId, UUID doctorUserId) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (doctorUserId != null) targets.add(doctorUserId);
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));
        targets.addAll(hospitalStaffIds(incident.getAssignedHospitalId()));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(uid -> NotificationDispatchRequest.RecipientSpec.withActionRoute(uid, "/portals/doctor?incident=" + incidentId, true))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("DOCTOR_ASSIGNED", incident, activeResponderCount(incidentId))
        ));
        addDoctorPortalBroadcast(broadcasts, doctorUserId, "DOCTOR_ASSIGNED", "INCIDENT", incidentId, "Emergency case assigned to on-duty physician");
        addHospitalPortalBroadcast(broadcasts, incident.getAssignedHospitalId(), "DOCTOR_ASSIGNED", "INCIDENT", incidentId, "On-duty physician assigned to incoming case");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "DOCTOR_ASSIGNED:" + incidentId + ":" + doctorUserId + ":" + Instant.now().toEpochMilli(),
                "DOCTOR_ASSIGNED",
                NotificationType.DOCTOR_ASSIGNED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Physician Assigned to Emergency Case",
                "An on-duty physician has been assigned to coordinate receiving care.",
                "/portals/doctor?incident=" + incidentId,
                Map.of("status", incident.getStatus().name()),
                recipients,
                broadcasts
        ));
    }

    // Event #12 (INCIDENT_STATUS_CHANGED)
    public void notifyIncidentStatusChanged(Incident incident, UUID actorId, IncidentStatus nextStatus, String reason) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null && (actorId == null || !actorId.equals(incident.getReporterId()))) {
            targets.add(incident.getReporterId());
        }
        targets.addAll(assignedResponderIds(incidentId));
        targets.addAll(hospitalStaffIds(incident.getAssignedHospitalId()));
        if (incident.getAssignedDoctorId() != null) targets.add(incident.getAssignedDoctorId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("INCIDENT_STATUS_CHANGED", incident, activeResponderCount(incidentId))
        ));
        addHospitalPortalBroadcast(broadcasts, incident.getAssignedHospitalId(), "INCIDENT_STATUS_CHANGED",
                "INCIDENT", incidentId, "Incident transitioned to " + nextStatus.name());

        orchestrator.dispatch(new NotificationDispatchRequest(
                "INCIDENT_STATUS_CHANGED:" + incidentId + ":" + nextStatus.name() + ":" + Instant.now().toEpochMilli(),
                "INCIDENT_STATUS_CHANGED",
                NotificationType.STATUS_CHANGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                "Incident Status Updated",
                "Emergency status is now " + nextStatus.name().replace('_', ' ') + ".",
                "/emergencies/" + incidentId,
                Map.of("status", nextStatus.name()),
                recipients,
                broadcasts
        ));
    }

    public void notifyHospitalCaseAcknowledged(Incident incident, UUID actorId, UUID hospitalId, boolean accepted, String notes) {
        if (orchestrator == null || incident == null || incident.getId() == null) {
            return;
        }
        UUID incidentId = incident.getId();
        Set<UUID> targets = new LinkedHashSet<>();
        if (incident.getReporterId() != null) targets.add(incident.getReporterId());
        targets.addAll(assignedResponderIds(incidentId));
        if (incident.getAssignedDoctorId() != null) targets.add(incident.getAssignedDoctorId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        String verb = accepted ? "accepted" : "flagged for diversion";
        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/ecc/incidents",
                eccEnvelope("INCIDENT_STATUS_CHANGED", incident, activeResponderCount(incidentId))
        ));
        addHospitalPortalBroadcast(broadcasts, hospitalId, "INCIDENT_STATUS_CHANGED",
                "INCIDENT", incidentId, "Hospital " + verb + " incoming case");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "INCIDENT_STATUS_CHANGED:" + incidentId + ":HOSP_ACK:" + accepted + ":" + Instant.now().toEpochMilli(),
                "INCIDENT_STATUS_CHANGED",
                NotificationType.STATUS_CHANGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.HIGH,
                "INCIDENT",
                incidentId,
                actorId,
                accepted ? "Hospital Confirmed Incoming Case" : "Hospital Requested Case Diversion",
                "Receiving hospital has " + verb + " the incoming emergency case.",
                "/emergencies/" + incidentId,
                Map.of("accepted", accepted),
                recipients,
                broadcasts
        ));
    }

    // Event #13 (HANDOVER_CREATED) — Zero PHI!
    public void notifyHandoverCreated(MedicalHandover handover, Incident incident) {
        if (orchestrator == null || handover == null || handover.getId() == null) {
            return;
        }
        Set<UUID> targets = new LinkedHashSet<>();
        targets.addAll(hospitalStaffIds(handover.getReceivingHospitalId()));
        UUID doctorId = handover.getAssignedDoctorId() != null
                ? handover.getAssignedDoctorId()
                : (incident != null ? incident.getAssignedDoctorId() : null);
        if (doctorId != null) {
            targets.add(doctorId);
        }

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(uid -> NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        uid, "/portals/hospital?handover=" + handover.getId(), true))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addHospitalPortalBroadcast(broadcasts, handover.getReceivingHospitalId(), "HANDOVER_CREATED",
                "MEDICAL_HANDOVER", handover.getId(), "New incoming EMS clinical handover awaiting review");
        addDoctorPortalBroadcast(broadcasts, doctorId, "HANDOVER_CREATED",
                "MEDICAL_HANDOVER", handover.getId(), "New incoming EMS clinical handover awaiting review");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "HANDOVER_CREATED:" + handover.getId() + ":v1",
                "HANDOVER_CREATED",
                NotificationType.HANDOVER_CREATED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.CRITICAL,
                "MEDICAL_HANDOVER",
                handover.getId(),
                handover.getEmsResponderId(),
                "Incoming Medical Handover",
                "A new incoming medical handover is awaiting review in your portal.",
                "/portals/hospital?handover=" + handover.getId(),
                Map.of("incidentId", handover.getIncidentId().toString()),
                recipients,
                broadcasts
        ));
    }

    // Event #14 (HANDOVER_ACKNOWLEDGED)
    public void notifyHandoverAcknowledged(MedicalHandover handover, UUID actorId) {
        if (orchestrator == null || handover == null || handover.getId() == null) {
            return;
        }
        Set<UUID> targets = new LinkedHashSet<>();
        if (handover.getEmsResponderId() != null) targets.add(handover.getEmsResponderId());
        targets.addAll(enabledUsersWithRoles(List.of("EMS")));

        List<NotificationDispatchRequest.RecipientSpec> recipients = targets.stream()
                .map(NotificationDispatchRequest.RecipientSpec::inAppAndWebsocket)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "HANDOVER_ACKNOWLEDGED:" + handover.getId() + ":v1",
                "HANDOVER_ACKNOWLEDGED",
                NotificationType.HANDOVER_ACKNOWLEDGED,
                NotificationCategory.EMERGENCY,
                NotificationPriority.NORMAL,
                "MEDICAL_HANDOVER",
                handover.getId(),
                actorId,
                "Medical Handover Acknowledged",
                "Receiving hospital clinician acknowledged the EMS patient handover.",
                "/ecc?incident=" + handover.getIncidentId(),
                Map.of("incidentId", handover.getIncidentId().toString()),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/portals/hospital/" + handover.getReceivingHospitalId(),
                        new NotificationDtos.PortalQueueEnvelope(
                                "HANDOVER_ACKNOWLEDGED",
                                "hospital",
                                handover.getReceivingHospitalId().toString(),
                                "MEDICAL_HANDOVER",
                                handover.getId().toString(),
                                "Handover acknowledged",
                                Instant.now()
                        )
                ))
        ));
    }

    // Event #15 (DISASTER_MODE_ACTIVATED)
    public void notifyDisasterActivated(DisasterModeState state, UUID actorId) {
        if (orchestrator == null || state == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = users.findByEnabledTrue().stream()
                .map(UserAccount::getId)
                .map(NotificationDispatchRequest.RecipientSpec::allChannels)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "DISASTER_MODE_ACTIVATED:1:" + Instant.now().toEpochMilli(),
                "DISASTER_MODE_ACTIVATED",
                NotificationType.SYSTEM,
                NotificationCategory.DISASTER,
                NotificationPriority.CRITICAL,
                "DISASTER",
                null,
                actorId,
                "DISASTER MODE ACTIVATED: " + state.getDisasterType(),
                "Disaster response level " + state.getDisasterLevel() + " initiated for " + state.getAffectedArea()
                        + ". Follow START triage protocols (prototype simulation).",
                "/disaster",
                Map.of("disasterType", state.getDisasterType(), "disasterLevel", state.getDisasterLevel()),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/disaster",
                        new NotificationDtos.DisasterBroadcastEnvelope(
                                "DISASTER_MODE_ACTIVATED",
                                true,
                                state.getDisasterType(),
                                state.getDisasterLevel(),
                                state.getAffectedArea(),
                                state.getActivatedAt()
                        )
                ))
        ));
    }

    // Event #16 (DISASTER_MODE_DEACTIVATED)
    public void notifyDisasterDeactivated(DisasterModeState state, UUID actorId) {
        if (orchestrator == null || state == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = users.findByEnabledTrue().stream()
                .map(UserAccount::getId)
                .map(NotificationDispatchRequest.RecipientSpec::inAppAndWebsocket)
                .toList();

        orchestrator.dispatch(new NotificationDispatchRequest(
                "DISASTER_MODE_DEACTIVATED:1:" + Instant.now().toEpochMilli(),
                "DISASTER_MODE_DEACTIVATED",
                NotificationType.SYSTEM,
                NotificationCategory.DISASTER,
                NotificationPriority.NORMAL,
                "DISASTER",
                null,
                actorId,
                "Disaster Mode Deactivated",
                "Operations returned to standard emergency response protocol.",
                "/disaster",
                Map.of("active", false),
                recipients,
                List.of(new NotificationDispatchRequest.TopicBroadcast(
                        "/topic/disaster",
                        new NotificationDtos.DisasterBroadcastEnvelope(
                                "DISASTER_MODE_DEACTIVATED",
                                false,
                                state.getDisasterType(),
                                state.getDisasterLevel(),
                                state.getAffectedArea(),
                                state.getActivatedAt()
                        )
                ))
        ));
    }

    private List<UUID> findEligibleNearbyVolunteerIds(Incident incident, UUID reporterId) {
        if (volunteerProfiles == null || certifications == null || volunteerSkills == null
                || responses == null || dispatchProperties == null) {
            return List.of();
        }
        List<VolunteerProfile> available = volunteerProfiles.findByAvailableTrueAndVerifiedTrue();
        if (available.isEmpty()) {
            return List.of();
        }
        Set<UUID> busyVolunteers = responses.findAllByResponseStatusIn(ACTIVE_MISSIONS).stream()
                .map(EmergencyResponse::getVolunteerId)
                .collect(Collectors.toSet());

        List<UUID> candidateIds = available.stream()
                .filter(vp -> vp.getLatitude() != null && vp.getLongitude() != null)
                .filter(vp -> !vp.getUserId().equals(reporterId))
                .filter(vp -> !busyVolunteers.contains(vp.getUserId()))
                .filter(vp -> SmartDispatchService.haversineKm(
                        vp.getLatitude(), vp.getLongitude(),
                        incident.getLatitude(), incident.getLongitude()) <= dispatchProperties.maximumRadiusKm())
                .map(VolunteerProfile::getUserId)
                .toList();

        if (candidateIds.isEmpty()) {
            return List.of();
        }

        String emergencyCode = incident.getEmergencyType() != null ? incident.getEmergencyType().getCode() : "OTHER";
        Set<String> requiredSkills = SmartDispatchService.requiredSkillsFor(emergencyCode);

        Map<UUID, Set<String>> skillsByVolunteer = new HashMap<>();
        for (Object[] row : volunteerSkills.findSkillCodesByVolunteerIds(candidateIds)) {
            if (row != null && row.length >= 2 && row[0] != null && row[1] != null) {
                UUID vid = row[0] instanceof UUID u ? u : UUID.fromString(row[0].toString());
                skillsByVolunteer.computeIfAbsent(vid, k -> new HashSet<>()).add(row[1].toString());
            }
        }

        Instant now = Instant.now();
        List<UUID> matched = new ArrayList<>();
        for (UUID vid : candidateIds) {
            Set<String> mySkills = skillsByVolunteer.getOrDefault(vid, Set.of());
            if (mySkills.containsAll(requiredSkills) && certifications.hasValidCertification(vid, now)) {
                matched.add(vid);
            }
        }
        return matched;
    }

    private List<UUID> enabledUsersWithRoles(Collection<String> roleCodes) {
        if (users == null) return List.of();
        return users.findEnabledUserIdsByRoleCodes(roleCodes);
    }

    private Set<UUID> assignedResponderIds(UUID incidentId) {
        if (responses == null) return Set.of();
        return responses.findAllByIncidentId(incidentId).stream()
                .map(EmergencyResponse::getVolunteerId)
                .collect(Collectors.toCollection(LinkedHashSet::new));
    }

    private Set<UUID> activeResponderIds(UUID incidentId) {
        if (responses == null) return Set.of();
        return responses.findAllByIncidentId(incidentId).stream()
                .filter(r -> r.getResponseStatus().isActive())
                .map(EmergencyResponse::getVolunteerId)
                .collect(Collectors.toCollection(LinkedHashSet::new));
    }

    private int activeResponderCount(UUID incidentId) {
        if (responses == null) return 0;
        return (int) responses.countByIncidentIdAndResponseStatusIn(incidentId, ACTIVE_MISSIONS);
    }

    private List<UUID> hospitalStaffIds(UUID hospitalId) {
        if (hospitalPartnerRequests == null || hospitalId == null) return List.of();
        return hospitalPartnerRequests.findByHospitalIdAndStatus(hospitalId, "APPROVED").stream()
                .map(HospitalPartnerRequest::getUserId)
                .toList();
    }

    private void addHospitalPortalBroadcast(
            List<NotificationDispatchRequest.TopicBroadcast> broadcasts,
            UUID hospitalId,
            String eventType,
            String entityType,
            UUID entityId,
            String summary
    ) {
        if (hospitalId == null) return;
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/portals/hospital/" + hospitalId,
                new NotificationDtos.PortalQueueEnvelope(
                        eventType, "hospital", hospitalId.toString(),
                        entityType, entityId.toString(), summary, Instant.now()
                )
        ));
    }

    private void addDoctorPortalBroadcast(
            List<NotificationDispatchRequest.TopicBroadcast> broadcasts,
            UUID doctorUserId,
            String eventType,
            String entityType,
            UUID entityId,
            String summary
    ) {
        if (medicalProviders == null || doctorUserId == null) return;
        for (MedicalProvider provider : medicalProviders.findByOwnerUserId(doctorUserId)) {
            broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                    "/topic/portals/doctor/" + provider.getId(),
                    new NotificationDtos.PortalQueueEnvelope(
                            eventType, "doctor", provider.getId().toString(),
                            entityType, entityId.toString(), summary, Instant.now()
                    )
            ));
        }
    }

    private NotificationDtos.EccIncidentFeedEnvelope eccEnvelope(String eventType, Incident incident, int responderCount) {
        return new NotificationDtos.EccIncidentFeedEnvelope(
                eventType,
                incident.getId().toString(),
                incident.getEmergencyType() != null ? incident.getEmergencyType().getCode() : "OTHER",
                incident.getPriority(),
                incident.getStatus().name(),
                incident.getTriageTag(),
                incident.getLatitude(),
                incident.getLongitude(),
                responderCount,
                Instant.now()
        );
    }
}
