package com.smartaid.platform.ems;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyBoolean;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentDtos;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.incident.IncidentStatusHistoryRepository;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class EmsMultiResponderServiceTest {
    private IncidentRepository incidents;
    private IncidentStatusHistoryRepository history;
    private IncidentService incidentService;
    private EmergencyResponseRepository responses;
    private VolunteerProfileRepository profiles;
    private VolunteerCertificationRepository certifications;
    private AuditService audit;
    private EmsService emsService;

    private UUID emsId;
    private UUID incidentId;
    private Incident incident;

    @BeforeEach
    void setUp() {
        incidents = mock(IncidentRepository.class);
        history = mock(IncidentStatusHistoryRepository.class);
        incidentService = mock(IncidentService.class);
        responses = mock(EmergencyResponseRepository.class);
        profiles = mock(VolunteerProfileRepository.class);
        certifications = mock(VolunteerCertificationRepository.class);
        audit = mock(AuditService.class);

        emsService = new EmsService(incidents, history, incidentService, responses, profiles, certifications, audit);

        emsId = UUID.randomUUID();
        incidentId = UUID.randomUUID();
        incident = new Incident(UUID.randomUUID(), new EmergencyType("CARDIAC", "Cardiac"), 30.0444, 31.2357, "Urgent", "CRITICAL");
        incident.setId(incidentId);
        incident.moveTo(IncidentStatus.SEARCHING);

        when(incidents.findByIdForUpdate(incidentId)).thenReturn(Optional.of(incident));
        when(incidents.findById(incidentId)).thenReturn(Optional.of(incident));
        when(history.findByIncidentIdOrderByCreatedAtAsc(incidentId)).thenReturn(List.of());
        when(responses.save(any(EmergencyResponse.class))).thenAnswer(inv -> inv.getArgument(0));
    }

    private void stubReadyVolunteer(UUID id) {
        VolunteerProfile vp = new VolunteerProfile(id);
        vp.setVerified(true);
        vp.setAvailable(true);
        vp.updateLocation(30.045, 31.236);
        when(profiles.findById(id)).thenReturn(Optional.of(vp));
        when(profiles.findByIdForUpdate(id)).thenReturn(Optional.of(vp));
        when(certifications.hasValidCertification(eq(id), any())).thenReturn(true);
        when(responses.existsByIncidentIdAndVolunteerId(incidentId, id)).thenReturn(false);
        when(responses.findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(eq(id), any()))
            .thenReturn(Optional.empty());
    }

    @Test
    void assignResponders_assigns_up_to_three_with_default_tasks_and_transitions_searching() {
        UUID v1 = UUID.randomUUID();
        UUID v2 = UUID.randomUUID();
        UUID v3 = UUID.randomUUID();
        stubReadyVolunteer(v1);
        stubReadyVolunteer(v2);
        stubReadyVolunteer(v3);

        when(responses.countByIncidentIdAndResponseStatusIn(eq(incidentId), anyList())).thenReturn(0L);
        when(incidentService.summarizeResponders(anyList(), anyBoolean())).thenReturn(List.of(
            new IncidentDtos.IncidentResponderSummary(v1.toString(), "V1", "ACCEPTED", "PRIMARY_RESPONSE", "n1", 2, Instant.now(), Instant.now(), 30.045, 31.236),
            new IncidentDtos.IncidentResponderSummary(v2.toString(), "V2", "ACCEPTED", "TRIAGE_CPR_SUPPORT", "n2", 2, Instant.now(), Instant.now(), 30.045, 31.236),
            new IncidentDtos.IncidentResponderSummary(v3.toString(), "V3", "ACCEPTED", "AED_CROWD_CONTROL", "n3", 2, Instant.now(), Instant.now(), 30.045, 31.236)
        ));

        EmsDtos.AssignRespondersRequest req = new EmsDtos.AssignRespondersRequest(List.of(
            new EmsDtos.ResponderAssignmentItem(v1, null, null),
            new EmsDtos.ResponderAssignmentItem(v2, null, "Bring airway kit"),
            new EmsDtos.ResponderAssignmentItem(v3, null, null)
        ));

        EmsDtos.IncidentDetail detail = emsService.assignResponders(emsId, incidentId, req);

        assertEquals(3, detail.responders().size());
        verify(incidentService).assignResponder(incident, v1);
        verify(audit).record(eq(emsId), eq("EMS_RESPONDERS_ASSIGNED"), eq("INCIDENT"), eq(incidentId), any());
    }

    @Test
    void assignResponders_preserves_ems_assigned_status_without_downgrade() {
        incident.moveTo(IncidentStatus.EMS_ASSIGNED);
        UUID v1 = UUID.randomUUID();
        stubReadyVolunteer(v1);
        when(responses.countByIncidentIdAndResponseStatusIn(eq(incidentId), anyList())).thenReturn(0L);
        when(incidentService.summarizeResponders(anyList(), anyBoolean())).thenReturn(List.of());

        emsService.assignResponders(emsId, incidentId, new EmsDtos.AssignRespondersRequest(
            List.of(new EmsDtos.ResponderAssignmentItem(v1, "TRIAGE_CPR_SUPPORT", null))
        ));

        assertEquals(IncidentStatus.EMS_ASSIGNED, incident.getStatus());
        verify(incidentService, never()).assignResponder(any(), any());
    }

    @Test
    void assignResponders_rejects_invalid_states_and_conflicts() {
        UUID v1 = UUID.randomUUID();
        stubReadyVolunteer(v1);

        // Duplicate in request -> 400
        ApiException dupReq = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(
                new EmsDtos.ResponderAssignmentItem(v1, null, null),
                new EmsDtos.ResponderAssignmentItem(v1, null, null)
            ))));
        assertEquals(HttpStatus.BAD_REQUEST, dupReq.status());
        assertEquals("DUPLICATE_VOLUNTEER_IN_REQUEST", dupReq.code());

        // > 3 active -> 409 MAX_RESPONDERS_ASSIGNED
        when(responses.countByIncidentIdAndResponseStatusIn(eq(incidentId), anyList())).thenReturn(3L);
        ApiException maxEx = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(new EmsDtos.ResponderAssignmentItem(v1, null, null)))));
        assertEquals(HttpStatus.CONFLICT, maxEx.status());
        assertEquals("MAX_RESPONDERS_ASSIGNED", maxEx.code());

        // Already assigned -> 409 VOLUNTEER_ALREADY_ASSIGNED
        when(responses.countByIncidentIdAndResponseStatusIn(eq(incidentId), anyList())).thenReturn(1L);
        when(responses.existsByIncidentIdAndVolunteerId(incidentId, v1)).thenReturn(true);
        ApiException alreadyEx = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(new EmsDtos.ResponderAssignmentItem(v1, null, null)))));
        assertEquals(HttpStatus.CONFLICT, alreadyEx.status());
        assertEquals("VOLUNTEER_ALREADY_ASSIGNED", alreadyEx.code());

        // Active mission elsewhere -> 409 ACTIVE_MISSION
        when(responses.existsByIncidentIdAndVolunteerId(incidentId, v1)).thenReturn(false);
        when(responses.findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(eq(v1), any()))
            .thenReturn(Optional.of(new EmergencyResponse(UUID.randomUUID(), v1, 3)));
        ApiException activeEx = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(new EmsDtos.ResponderAssignmentItem(v1, null, null)))));
        assertEquals(HttpStatus.CONFLICT, activeEx.status());
        assertEquals("ACTIVE_MISSION", activeEx.code());

        // Unready volunteer -> 409 VOLUNTEER_NOT_READY
        VolunteerProfile unverified = new VolunteerProfile(v1);
        unverified.setVerified(false);
        when(profiles.findById(v1)).thenReturn(Optional.of(unverified));
        when(profiles.findByIdForUpdate(v1)).thenReturn(Optional.of(unverified));
        ApiException notReadyEx = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(new EmsDtos.ResponderAssignmentItem(v1, null, null)))));
        assertEquals(HttpStatus.CONFLICT, notReadyEx.status());
        assertEquals("VOLUNTEER_NOT_READY", notReadyEx.code());

        // Terminal incident -> 409 INCIDENT_UNAVAILABLE
        incident.moveTo(IncidentStatus.RESOLVED);
        ApiException terminalEx = assertThrows(ApiException.class, () -> emsService.assignResponders(emsId, incidentId,
            new EmsDtos.AssignRespondersRequest(List.of(new EmsDtos.ResponderAssignmentItem(v1, null, null)))));
        assertEquals(HttpStatus.CONFLICT, terminalEx.status());
        assertEquals("INCIDENT_UNAVAILABLE", terminalEx.code());
    }
}
