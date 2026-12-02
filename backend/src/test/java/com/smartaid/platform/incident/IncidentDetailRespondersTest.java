package com.smartaid.platform.incident;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.anyIterable;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.notification.NotificationService;
import com.smartaid.platform.triage.TriageAssessmentRepository;
import com.smartaid.platform.triage.TriageService;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.lang.reflect.Field;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.messaging.simp.SimpMessagingTemplate;

class IncidentDetailRespondersTest {
    private IncidentRepository incidents;
    private EmergencyTypeRepository emergencyTypes;
    private IncidentStatusHistoryRepository history;
    private TriageAssessmentRepository triageAssessments;
    private TriageService triage;
    private AuditService audit;
    private SimpMessagingTemplate websocket;
    private NotificationService notifications;
    private IncidentIdempotencyKeyRepository idempotencyKeys;
    private EmergencyResponseRepository responses;
    private UserAccountRepository users;
    private VolunteerProfileRepository volunteerProfiles;
    private IncidentService service;

    @BeforeEach
    void setUp() {
        incidents = mock(IncidentRepository.class);
        emergencyTypes = mock(EmergencyTypeRepository.class);
        history = mock(IncidentStatusHistoryRepository.class);
        triageAssessments = mock(TriageAssessmentRepository.class);
        triage = mock(TriageService.class);
        audit = mock(AuditService.class);
        websocket = mock(SimpMessagingTemplate.class);
        notifications = mock(NotificationService.class);
        idempotencyKeys = mock(IncidentIdempotencyKeyRepository.class);
        responses = mock(EmergencyResponseRepository.class);
        users = mock(UserAccountRepository.class);
        volunteerProfiles = mock(VolunteerProfileRepository.class);

        service = new IncidentService(
            incidents, emergencyTypes, history, triageAssessments, triage, audit,
            websocket, notifications, idempotencyKeys, responses, users, volunteerProfiles
        );
    }

    @Test
    void detail_exposes_live_responder_coords_to_reporter_ems_and_active_assigned_volunteer() throws Exception {
        UUID reporterId = UUID.randomUUID();
        UUID volunteer1Id = UUID.randomUUID();
        UUID volunteer2Id = UUID.randomUUID();
        UUID emsId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();

        Incident incident = new Incident(reporterId, new EmergencyType("CARDIAC", "Cardiac"), 30.04, 31.23, "Chest pain", "CRITICAL");
        incident.setId(incidentId);
        incident.moveTo(IncidentStatus.RESPONDER_ASSIGNED);

        EmergencyResponse activeResp = new EmergencyResponse(incidentId, volunteer1Id, 4, "PRIMARY_RESPONSE", "En route");
        EmergencyResponse cancelledResp = new EmergencyResponse(incidentId, volunteer2Id, 6, "TRIAGE_CPR_SUPPORT", "Cancelled");
        cancelledResp.moveTo(MissionStatus.CANCELLED);

        UserAccount u1 = userWithId(volunteer1Id, "v1@smartaid.local", "Responder One");
        UserAccount u2 = userWithId(volunteer2Id, "v2@smartaid.local", "Responder Two");
        VolunteerProfile vp1 = new VolunteerProfile(volunteer1Id);
        vp1.updateLocation(30.045, 31.236);
        VolunteerProfile vp2 = new VolunteerProfile(volunteer2Id);
        vp2.updateLocation(30.099, 31.299);

        when(incidents.findById(incidentId)).thenReturn(Optional.of(incident));
        when(history.findByIncidentIdOrderByCreatedAtAsc(incidentId)).thenReturn(List.of());
        when(responses.findAllByIncidentId(incidentId)).thenReturn(List.of(activeResp, cancelledResp));
        when(users.findAllById(anyIterable())).thenReturn(List.of(u1, u2));
        when(volunteerProfiles.findAllById(anyIterable())).thenReturn(List.of(vp1, vp2));

        // Reporter sees active responder coordinates, not cancelled responder coordinates
        IncidentDtos.IncidentDetailResponse reporterView = service.detail(reporterId, false, incidentId);
        assertEquals(2, reporterView.responders().size());
        assertEquals("Responder One", reporterView.responders().get(0).displayName());
        assertNotNull(reporterView.responders().get(0).latitude());
        assertEquals(30.045, reporterView.responders().get(0).latitude());
        assertNull(reporterView.responders().get(1).latitude());
        assertNull(reporterView.responders().get(1).longitude());

        // EMS sees active responder coordinates
        IncidentDtos.IncidentDetailResponse emsView = service.detail(emsId, true, incidentId);
        assertEquals(30.045, emsView.responders().get(0).latitude());

        // Active assigned volunteer sees active responder coordinates
        IncidentDtos.IncidentDetailResponse activeVolunteerView = service.detail(volunteer1Id, false, incidentId);
        assertEquals(30.045, activeVolunteerView.responders().get(0).latitude());

        // Cancelled volunteer still has historical access to detail but MUST NOT receive live coords
        IncidentDtos.IncidentDetailResponse cancelledVolunteerView = service.detail(volunteer2Id, false, incidentId);
        assertNull(cancelledVolunteerView.responders().get(0).latitude());
    }

    @Test
    void detail_strips_responder_coords_when_incident_is_terminal_and_blocks_unrelated_caller() throws Exception {
        UUID reporterId = UUID.randomUUID();
        UUID volunteerId = UUID.randomUUID();
        UUID strangerId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();

        Incident incident = new Incident(reporterId, new EmergencyType("MEDICAL", "Medical"), 30.04, 31.23, "Note", "HIGH");
        incident.setId(incidentId);
        incident.moveTo(IncidentStatus.RESOLVED);

        EmergencyResponse resp = new EmergencyResponse(incidentId, volunteerId, 4, "PRIMARY_RESPONSE", "Done");
        UserAccount u1 = userWithId(volunteerId, "v1@smartaid.local", "Responder One");

        when(incidents.findById(incidentId)).thenReturn(Optional.of(incident));
        when(history.findByIncidentIdOrderByCreatedAtAsc(incidentId)).thenReturn(List.of());
        when(responses.findAllByIncidentId(incidentId)).thenReturn(List.of(resp));
        when(users.findAllById(anyIterable())).thenReturn(List.of(u1));

        IncidentDtos.IncidentDetailResponse resolvedView = service.detail(reporterId, false, incidentId);
        assertEquals(1, resolvedView.responders().size());
        assertNull(resolvedView.responders().get(0).latitude());
        assertNull(resolvedView.responders().get(0).longitude());

        ApiException forbidden = assertThrows(ApiException.class, () -> service.detail(strangerId, false, incidentId));
        assertEquals(HttpStatus.FORBIDDEN, forbidden.status());
        assertEquals("ACCESS_DENIED", forbidden.code());
    }

    private UserAccount userWithId(UUID id, String email, String displayName) throws Exception {
        UserAccount ua = new UserAccount(email, "hash", displayName, mock(Role.class));
        Field f = UserAccount.class.getDeclaredField("id");
        f.setAccessible(true);
        f.set(ua, id);
        return ua;
    }
}
