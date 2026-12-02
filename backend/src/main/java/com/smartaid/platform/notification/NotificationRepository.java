package com.smartaid.platform.notification;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;
public interface NotificationRepository extends JpaRepository<NotificationRecord, UUID> {
    List<NotificationRecord> findTop100ByUserIdOrderByCreatedAtDesc(UUID userId);
    Optional<NotificationRecord> findByIdAndUserId(UUID id, UUID userId);

    long countByUserIdAndReadAtIsNull(UUID userId);

    /** One notification row per enabled user, created in a single statement. */
    @Modifying
    @Query(value = """
            INSERT INTO notifications (id, user_id, type, title, body, created_at)
            SELECT gen_random_uuid(), u.id, :type, :title, :body, now()
            FROM users u WHERE u.enabled = TRUE
            """, nativeQuery = true)
    int insertForAllEnabledUsers(@Param("type") String type, @Param("title") String title, @Param("body") String body);
}
