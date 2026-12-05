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

    /**
     * This helper is called after the donation has been locked by the owning
     * pharmacy transaction. Joining that transaction avoids a second
     * connection waiting on the row lock held by its caller.
     */
    @Transactional(propagation = Propagation.MANDATORY)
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
