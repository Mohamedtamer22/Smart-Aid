package com.smartaid.platform.healthcare;

import java.time.Instant;
import java.util.UUID;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Component
public class MedicineDonationExpiryHelper {
    private final MedicineDonationRepository donations;

    public MedicineDonationExpiryHelper(MedicineDonationRepository donations) {
        this.donations = donations;
    }

    @Transactional(propagation = Propagation.REQUIRES_NEW)
    public void markExpiredBlocked(UUID donationId, UUID reviewerId, String reason) {
        donations.findById(donationId).ifPresent(donation -> {
            donation.setStatus("EXPIRED_BLOCKED");
            donation.setReviewedBy(reviewerId);
            donation.setReviewedAt(Instant.now());
            if (reason != null && !reason.isBlank()) {
                donation.setRejectionReason(reason);
            }
            donations.saveAndFlush(donation);
        });
    }
}
