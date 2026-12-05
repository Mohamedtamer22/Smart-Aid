package com.smartaid.platform.notification;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface UserPushTokenRepository extends JpaRepository<UserPushToken, UUID> {
    Optional<UserPushToken> findByFcmToken(String fcmToken);

    Optional<UserPushToken> findByFcmTokenAndUserId(String fcmToken, UUID userId);

    List<UserPushToken> findByUserIdAndActiveTrue(UUID userId);

    List<UserPushToken> findByUserIdInAndActiveTrue(Collection<UUID> userIds);
}
