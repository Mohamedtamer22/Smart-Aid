package com.smartaid.platform.audit;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.slf4j.MDC;

class AuditServiceTest {

    @Test
    void record_persistsMetadataAndTraceId() {
        AuditLogRepository repo = mock(AuditLogRepository.class);
        when(repo.save(any(AuditLog.class))).thenAnswer(inv -> inv.getArgument(0));
        AuditService service = new AuditService(repo);

        UUID actorId = UUID.randomUUID();
        UUID entityId = UUID.randomUUID();
        MDC.put("traceId", "trace-xyz-123");
        try {
            service.record(actorId, "HOSPITAL_ASSIGNED", "INCIDENT", entityId,
                    Map.of("hospitalId", "h-1", "etaMinutes", 7));
        } finally {
            MDC.clear();
        }

        ArgumentCaptor<AuditLog> captor = ArgumentCaptor.forClass(AuditLog.class);
        verify(repo).save(captor.capture());
        AuditLog saved = captor.getValue();
        assertEquals(actorId, saved.getActorId());
        assertEquals("HOSPITAL_ASSIGNED", saved.getAction());
        assertEquals("INCIDENT", saved.getEntityType());
        assertEquals(entityId, saved.getEntityId());
        assertEquals("trace-xyz-123", saved.getTraceId());
        assertNotNull(saved.getMetadata());
        assertEquals("h-1", saved.getMetadata().get("hospitalId"));
        assertEquals(7, saved.getMetadata().get("etaMinutes"));
    }
}
