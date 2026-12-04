package com.smartaid.platform.notification;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface NotificationEventRepository extends JpaRepository<NotificationEvent, UUID> {
    Optional<NotificationEvent> findByEventKey(String eventKey);

    @Query("SELECT e FROM NotificationEvent e WHERE e.processedAt IS NULL AND e.createdAt <= :cutoff ORDER BY e.createdAt ASC")
    List<NotificationEvent> findUnprocessedBefore(@Param("cutoff") Instant cutoff, Pageable pageable);
}
