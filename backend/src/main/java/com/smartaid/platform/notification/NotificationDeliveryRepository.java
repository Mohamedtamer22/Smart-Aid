package com.smartaid.platform.notification;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface NotificationDeliveryRepository extends JpaRepository<NotificationDelivery, UUID> {
    Optional<NotificationDelivery> findByEventIdAndUserIdAndChannel(UUID eventId, UUID userId, DeliveryChannel channel);

    List<NotificationDelivery> findByEventId(UUID eventId);

    List<NotificationDelivery> findByEventIdAndStatus(UUID eventId, DeliveryStatus status);

    @Query("SELECT d FROM NotificationDelivery d WHERE d.channel = :channel AND d.status IN :statuses AND (d.nextRetryAt IS NULL OR d.nextRetryAt <= :now) ORDER BY d.createdAt ASC")
    List<NotificationDelivery> findDueDeliveries(
            @Param("channel") DeliveryChannel channel,
            @Param("statuses") Collection<DeliveryStatus> statuses,
            @Param("now") Instant now,
            Pageable pageable
    );
}
