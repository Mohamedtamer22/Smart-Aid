package com.smartaid.platform.exception;

import org.springframework.http.HttpStatus;

/**
 * Signals a safely persisted medicine-donation expiry decision.
 *
 * <p>The enclosing allocation or review transaction must commit the
 * {@code EXPIRED_BLOCKED} status before this conflict reaches the REST layer.
 * It is deliberately narrower than {@link ApiException} so unrelated request
 * failures retain Spring's normal rollback behaviour.</p>
 */
public final class ExpiredMedicineDonationException extends ApiException {
    public ExpiredMedicineDonationException(String message) {
        super(HttpStatus.CONFLICT, "DONATION_EXPIRED", message);
    }
}
