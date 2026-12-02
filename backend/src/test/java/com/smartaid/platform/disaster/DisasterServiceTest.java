package com.smartaid.platform.disaster;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.notification.NotificationService;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;

class DisasterServiceTest {
    private IncidentRepository incidents;
    private DisasterModeStateRepository disasterStates;
    private EmergencyResponseRepository emergencyResponses;
    private AuditService audit;
    private NotificationService notifications;
    private DisasterService service;
    private AtomicReference<DisasterModeState> storedState;

    @BeforeEach
    void setUp() {
        incidents = mock(IncidentRepository.class);
        disasterStates = mock(DisasterModeStateRepository.class);
        emergencyResponses = mock(EmergencyResponseRepository.class);
        audit = mock(AuditService.class);
        notifications = mock(NotificationService.class);
        storedState = new AtomicReference<>(new DisasterModeState());

        when(disasterStates.findById((short) 1)).thenAnswer(inv -> Optional.of(storedState.get()));
        when(disasterStates.save(any(DisasterModeState.class))).thenAnswer(inv -> {
            DisasterModeState s = inv.getArgument(0);
            storedState.set(s);
            return s;
        });

        service = new DisasterService(incidents, disasterStates, emergencyResponses, audit, notifications);
    }

    @Test
    void initial_state_is_inactive() {
        when(incidents.countByStatusIn(anyList())).thenReturn(0L);
        DisasterDtos.DisasterStatus status = service.getStatus();
        assertFalse(status.active());
        assertEquals("NONE", status.disasterType());
        assertEquals("NORMAL", status.disasterLevel());
        assertEquals(0, status.respondersMobilizedCount());
        assertEquals("DATABASE_PERSISTED", status.sourceType());
    }

    @Test
    void activate_persists_state_uses_real_db_counts_and_broadcasts_alert() {
        UUID actorId = UUID.randomUUID();
        when(incidents.countByStatusIn(anyList())).thenReturn(5L);
        when(emergencyResponses.countByResponseStatusIn(anyList())).thenReturn(4L);

        DisasterDtos.ActivateDisasterRequest req = new DisasterDtos.ActivateDisasterRequest(
            "MASS_CASUALTY", "TIER_3", "Downtown Zone 4", 30.0, 31.0, 5.0, "Test activation"
        );
        DisasterDtos.DisasterStatus status = service.activate(actorId, req);

        assertTrue(status.active());
        assertEquals("MASS_CASUALTY", status.disasterType());
        assertEquals("TIER_3", status.disasterLevel());
        assertEquals("Downtown Zone 4", status.affectedArea());
        assertNotNull(status.activatedAt());
        assertEquals(4, status.respondersMobilizedCount());

        verify(disasterStates).save(any(DisasterModeState.class));
        verify(audit).record(eq(actorId), eq("DISASTER_MODE_ACTIVATED"), eq("DISASTER"), any(), any());
        verify(notifications).broadcast(eq(NotificationType.SYSTEM), anyString(), anyString());

        DisasterDtos.DisasterStatus deactivated = service.deactivate(actorId);
        assertFalse(deactivated.active());
        assertEquals(0, deactivated.respondersMobilizedCount());
        verify(audit).record(eq(actorId), eq("DISASTER_MODE_DEACTIVATED"), eq("DISASTER"), any(), any());
    }

    @Test
    void getOverview_aggregates_triage_categories_and_real_responder_counts() {
        EmergencyType cardiac = new EmergencyType("CARDIAC", "Cardiac Arrest");
        EmergencyType trauma = new EmergencyType("TRAUMA", "Severe Trauma");
        EmergencyType minor = new EmergencyType("FAINTING", "Fainting");

        UUID id1 = UUID.randomUUID();
        UUID id2 = UUID.randomUUID();
        UUID id3 = UUID.randomUUID();

        Incident criticalInc = new Incident(UUID.randomUUID(), cardiac, 30.0, 31.0, "Critical patient", "CRITICAL");
        criticalInc.setId(id1);
        Incident highInc = new Incident(UUID.randomUUID(), trauma, 30.1, 31.1, "High priority patient", "HIGH");
        highInc.setId(id2);
        Incident lowInc = new Incident(UUID.randomUUID(), minor, 30.2, 31.2, "Walking patient", "LOW");
        lowInc.setId(id3);
        lowInc.updateTriage("BLACK", "Explicit triage override", UUID.randomUUID());

        when(incidents.countByStatusIn(anyList())).thenReturn(3L);
        when(incidents.findByStatusInOrderByCreatedAtDesc(anyList())).thenReturn(List.of(criticalInc, highInc, lowInc));
        when(emergencyResponses.countByIncidentIdsAndResponseStatusIn(anyList(), anyList()))
            .thenReturn(List.<Object[]>of(new Object[] { id1, 3L }, new Object[] { id2, 1L }));

        DisasterDtos.DisasterOverview overview = service.getOverview();
        assertEquals(1, overview.redCount());
        assertEquals(1, overview.yellowCount());
        assertEquals(0, overview.greenCount());
        assertEquals(1, overview.blackCount());
        assertEquals(3, overview.priorityQueue().size());
        assertEquals("RED", overview.priorityQueue().get(0).triageTag());
        assertEquals(3, overview.priorityQueue().get(0).assignedRespondersCount());
        assertEquals(1, overview.priorityQueue().get(1).assignedRespondersCount());
        assertEquals("BLACK", overview.priorityQueue().get(2).triageTag());
        assertEquals(0, overview.priorityQueue().get(2).assignedRespondersCount());
    }

    @Test
    void updateTriageTag_validates_tag_and_persists_to_incident() {
        UUID actorId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();
        Incident inc = new Incident(UUID.randomUUID(), new EmergencyType("MEDICAL", "Medical"), 30.0, 31.0, "Note", "HIGH");
        inc.setId(incidentId);

        when(incidents.findById(incidentId)).thenReturn(Optional.of(inc));

        service.updateTriageTag(actorId, incidentId, " red ", "Airway obstruction");
        assertEquals("RED", inc.getTriageTag());
        assertEquals("Airway obstruction", inc.getTriageNotes());
        verify(incidents).save(inc);

        ApiException invalidTag = assertThrows(ApiException.class,
            () -> service.updateTriageTag(actorId, incidentId, "PURPLE", null));
        assertEquals(HttpStatus.BAD_REQUEST, invalidTag.status());
        assertEquals("INVALID_TRIAGE_TAG", invalidTag.code());

        UUID missingId = UUID.randomUUID();
        when(incidents.findById(missingId)).thenReturn(Optional.empty());
        ApiException missing = assertThrows(ApiException.class,
            () -> service.updateTriageTag(actorId, missingId, "YELLOW", null));
        assertEquals(HttpStatus.NOT_FOUND, missing.status());
        assertEquals("INCIDENT_NOT_FOUND", missing.code());
    }
}
