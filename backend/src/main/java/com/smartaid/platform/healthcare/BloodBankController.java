package com.smartaid.platform.healthcare;

import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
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
@RequestMapping("/api")
public class BloodBankController {
    private final BloodBankService bloodBankService;

    public BloodBankController(BloodBankService bloodBankService) {
        this.bloodBankService = bloodBankService;
    }

    @GetMapping("/blood-banks")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.BloodBankResponse> listBloodBanks() {
        return bloodBankService.listBloodBanks();
    }

    @GetMapping("/blood-banks/{bankId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.BloodBankResponse getBloodBank(@PathVariable UUID bankId) {
        return bloodBankService.getBloodBank(bankId);
    }

    @PostMapping("/blood-banks")
    @PreAuthorize("hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.BloodBankResponse> createBloodBank(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateBloodBankRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(bloodBankService.createBloodBank(auth, request));
    }

    @GetMapping("/blood-banks/inventory")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.BloodInventoryResponse> searchInventory(@RequestParam(required = false) String bloodGroup) {
        return bloodBankService.searchBloodInventory(bloodGroup);
    }

    @GetMapping("/blood-banks/{bankId}/inventory")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.BloodInventoryResponse> getBankInventory(@PathVariable UUID bankId) {
        return bloodBankService.getBloodBankInventory(bankId);
    }

    @PutMapping("/blood-banks/{bankId}/inventory/{bloodGroup}")
    @PreAuthorize("hasAnyRole('BLOOD_BANK_STAFF', 'ADMIN')")
    public HealthcareDtos.BloodInventoryResponse updateInventory(
            Authentication auth,
            @PathVariable UUID bankId,
            @PathVariable String bloodGroup,
            @Valid @RequestBody HealthcareDtos.UpdateBloodInventoryRequest request
    ) {
        return bloodBankService.updateBloodInventory(auth, bankId, bloodGroup, request.unitsAvailable());
    }

    @PostMapping("/blood-requests")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.BloodRequestResponse> createBloodRequest(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateBloodRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(bloodBankService.createBloodRequest(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/blood-requests")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.BloodRequestResponse> listBloodRequests(Authentication auth) {
        return bloodBankService.listBloodRequests(auth);
    }

    @GetMapping("/blood-requests/{reqId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.BloodRequestResponse getBloodRequest(Authentication auth, @PathVariable UUID reqId) {
        return bloodBankService.getBloodRequest(auth, reqId);
    }

    @PatchMapping("/blood-requests/{reqId}/status")
    @PreAuthorize("hasAnyRole('BLOOD_BANK_STAFF', 'HOSPITAL', 'ADMIN')")
    public HealthcareDtos.BloodRequestResponse updateBloodRequestStatus(
            Authentication auth,
            @PathVariable UUID reqId,
            @Valid @RequestBody HealthcareDtos.UpdateStatusRequest request
    ) {
        return bloodBankService.updateBloodRequestStatus(auth, reqId, request);
    }

    @GetMapping("/blood-requests/{reqId}/matching-donors")
    @PreAuthorize("hasAnyRole('BLOOD_BANK_STAFF', 'HOSPITAL', 'ADMIN')")
    public HealthcareDtos.MatchingDonorsResponse getMatchingDonors(Authentication auth, @PathVariable UUID reqId) {
        return bloodBankService.getMatchingDonors(auth, reqId);
    }

    @GetMapping("/blood-donors/me")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.BloodDonorProfileResponse getMyDonorProfile(Authentication auth) {
        return bloodBankService.getMyDonorProfile(AuthContextHelper.userId(auth));
    }

    @PutMapping("/blood-donors/me")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.BloodDonorProfileResponse upsertMyDonorProfile(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.BloodDonorProfileRequest request
    ) {
        return bloodBankService.upsertMyDonorProfile(AuthContextHelper.userId(auth), request);
    }

    @PostMapping("/blood-donation-offers")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.BloodDonationOfferResponse> createDonationOffer(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateBloodDonationOfferRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(bloodBankService.createDonationOffer(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/blood-donation-offers/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.BloodDonationOfferResponse> myDonationOffers(Authentication auth) {
        return bloodBankService.myDonationOffers(AuthContextHelper.userId(auth));
    }

    @GetMapping("/blood-donation-offers")
    @PreAuthorize("hasAnyRole('BLOOD_BANK_STAFF', 'HOSPITAL', 'ADMIN')")
    public List<HealthcareDtos.BloodDonationOfferResponse> listDonationOffers(
            Authentication auth,
            @RequestParam(required = false) String status,
            @RequestParam(required = false) UUID bloodBankId
    ) {
        return bloodBankService.listDonationOffers(auth, status, bloodBankId);
    }

    @PatchMapping("/blood-donation-offers/{offerId}/status")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.BloodDonationOfferResponse updateDonationOfferStatus(
            Authentication auth,
            @PathVariable UUID offerId,
            @Valid @RequestBody HealthcareDtos.UpdateBloodOfferStatusRequest request
    ) {
        return bloodBankService.updateDonationOfferStatus(auth, offerId, request);
    }
}
