package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.Locale;

final class BloodCompatibility {
    private BloodCompatibility() { }

    static List<String> compatibleDonorGroupsForRecipient(String recipientGroup) {
        if (recipientGroup == null) {
            return List.of();
        }
        return switch (recipientGroup.trim().toUpperCase(Locale.ROOT)) {
            case "O-" -> List.of("O-");
            case "O+" -> List.of("O-", "O+");
            case "A-" -> List.of("O-", "A-");
            case "A+" -> List.of("O-", "O+", "A-", "A+");
            case "B-" -> List.of("O-", "B-");
            case "B+" -> List.of("O-", "O+", "B-", "B+");
            case "AB-" -> List.of("O-", "A-", "B-", "AB-");
            case "AB+" -> List.of("O-", "O+", "A-", "A+", "B-", "B+", "AB-", "AB+");
            default -> List.of();
        };
    }
}
