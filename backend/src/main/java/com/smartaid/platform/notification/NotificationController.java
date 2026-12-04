package com.smartaid.platform.notification;

import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/notifications")
@PreAuthorize("isAuthenticated()")
public class NotificationController {
    private final NotificationService notifications;

    public NotificationController(NotificationService notifications) {
        this.notifications = notifications;
    }

    @GetMapping
    public List<NotificationDtos.NotificationResponse> list(
            @RequestParam(defaultValue = "false") boolean unreadOnly,
            @RequestParam(required = false) String category,
            Authentication auth
    ) {
        return notifications.list(userId(auth), unreadOnly, category);
    }

    @GetMapping("/unread-count")
    public NotificationDtos.UnreadCountResponse unreadCount(Authentication auth) {
        return new NotificationDtos.UnreadCountResponse(notifications.unreadCount(userId(auth)));
    }

    @PostMapping("/read-all")
    public NotificationDtos.ReadAllResponse markAllRead(Authentication auth) {
        return notifications.markAllRead(userId(auth));
    }

    @PatchMapping("/{id}/read")
    public NotificationDtos.NotificationResponse markRead(@PathVariable UUID id, Authentication auth) {
        return notifications.markRead(userId(auth), id);
    }

    @PostMapping("/push-tokens")
    public NotificationDtos.RegisterPushTokenResponse registerPushToken(
            @Valid @RequestBody NotificationDtos.RegisterPushTokenRequest request,
            Authentication auth
    ) {
        return notifications.registerPushToken(userId(auth), request);
    }

    @DeleteMapping("/push-tokens/{token}")
    public ResponseEntity<Void> unregisterPushToken(@PathVariable String token, Authentication auth) {
        notifications.unregisterPushToken(userId(auth), token);
        return ResponseEntity.noContent().build();
    }

    @GetMapping("/preferences")
    public NotificationDtos.NotificationPreferencesDto getPreferences(Authentication auth) {
        return notifications.getPreferences(userId(auth));
    }

    @PutMapping("/preferences")
    public NotificationDtos.NotificationPreferencesDto updatePreferences(
            @Valid @RequestBody NotificationDtos.NotificationPreferencesDto request,
            Authentication auth
    ) {
        return notifications.updatePreferences(userId(auth), request);
    }

    private UUID userId(Authentication auth) {
        return (UUID) auth.getPrincipal();
    }
}
