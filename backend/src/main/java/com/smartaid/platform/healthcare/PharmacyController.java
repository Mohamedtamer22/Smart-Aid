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
public class PharmacyController {
    private final PharmacyService pharmacyService;

    public PharmacyController(PharmacyService pharmacyService) {
        this.pharmacyService = pharmacyService;
    }

    @GetMapping("/pharmacies")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.PharmacyResponse> listPharmacies(
            @RequestParam(defaultValue = "false") boolean emergencySuppliesOnly
    ) {
        return pharmacyService.listPharmacies(emergencySuppliesOnly);
    }

    @GetMapping("/pharmacies/{pharmacyId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.PharmacyResponse getPharmacy(@PathVariable UUID pharmacyId) {
        return pharmacyService.getPharmacy(pharmacyId);
    }

    @PostMapping("/pharmacies")
    @PreAuthorize("hasAnyRole('ADMIN', 'PHARMACIST')")
    public ResponseEntity<HealthcareDtos.PharmacyResponse> createPharmacy(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreatePharmacyRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(pharmacyService.createPharmacy(auth, request));
    }

    @GetMapping("/medicines")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicineResponse> listMedicines(
            @RequestParam(required = false) String query,
            @RequestParam(defaultValue = "false") boolean emergencySuppliesOnly
    ) {
        return pharmacyService.searchMedicines(query, emergencySuppliesOnly);
    }

    @GetMapping("/medicines/search")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicineResponse> searchMedicines(
            @RequestParam(required = false) String q,
            @RequestParam(defaultValue = "false") boolean emergencySuppliesOnly
    ) {
        return pharmacyService.searchMedicines(q, emergencySuppliesOnly);
    }

    @PostMapping("/medicines")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public ResponseEntity<HealthcareDtos.MedicineResponse> createMedicine(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateMedicineRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(pharmacyService.createMedicine(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/pharmacies/{pharmacyId}/inventory")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.PharmacyInventoryItemResponse> getInventory(@PathVariable UUID pharmacyId) {
        return pharmacyService.getPharmacyInventory(pharmacyId);
    }

    @PutMapping("/pharmacies/{pharmacyId}/inventory/{medicineId}")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.PharmacyInventoryResponse updateInventory(
            Authentication auth,
            @PathVariable UUID pharmacyId,
            @PathVariable UUID medicineId,
            @Valid @RequestBody HealthcareDtos.UpdateInventoryRequest request
    ) {
        return pharmacyService.updatePharmacyInventory(auth, pharmacyId, medicineId, request);
    }

    @PostMapping("/pharmacies/orders")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.MedicineOrderResponse> placeOrder(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateMedicineOrderRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(pharmacyService.placeMedicineOrder(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/pharmacies/orders/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicineOrderResponse> myOrders(Authentication auth) {
        return pharmacyService.myMedicineOrders(AuthContextHelper.userId(auth));
    }

    @GetMapping("/pharmacies/orders/pending")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public List<HealthcareDtos.MedicineOrderResponse> pendingOrders(Authentication auth) {
        return pharmacyService.pendingMedicineOrders(auth);
    }

    @GetMapping("/pharmacies/{pharmacyId}/orders")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public List<HealthcareDtos.MedicineOrderResponse> pharmacyOrders(
            Authentication auth,
            @PathVariable UUID pharmacyId,
            @RequestParam(required = false) String status
    ) {
        return pharmacyService.listPharmacyOrders(auth, pharmacyId, status);
    }

    @GetMapping("/pharmacies/orders/{orderId}")
    @PreAuthorize("isAuthenticated()")
    public HealthcareDtos.MedicineOrderResponse getOrder(Authentication auth, @PathVariable UUID orderId) {
        return pharmacyService.getMedicineOrder(auth, orderId);
    }

    @PatchMapping("/pharmacies/orders/{orderId}/status")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicineOrderResponse updateOrderStatus(
            Authentication auth,
            @PathVariable UUID orderId,
            @Valid @RequestBody HealthcareDtos.UpdateStatusRequest request
    ) {
        return pharmacyService.updateMedicineOrderStatus(auth, orderId, request);
    }

    @PostMapping("/pharmacies/orders/{orderId}/verify-prescription")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicineOrderResponse verifyPrescription(
            Authentication auth,
            @PathVariable UUID orderId,
            @Valid @RequestBody HealthcareDtos.VerifyPrescriptionRequest request
    ) {
        return pharmacyService.verifyPrescription(auth, orderId, request);
    }

    @PostMapping("/medicine-donations")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.MedicineDonationResponse> submitDonation(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateMedicineDonationRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(pharmacyService.submitMedicineDonation(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/medicine-donations/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicineDonationResponse> myDonations(Authentication auth) {
        return pharmacyService.myMedicineDonations(AuthContextHelper.userId(auth));
    }

    @GetMapping("/medicine-donations")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public List<HealthcareDtos.MedicineDonationResponse> listDonations(
            Authentication auth,
            @RequestParam(required = false) UUID pharmacyId,
            @RequestParam(required = false) String status
    ) {
        return pharmacyService.listMedicineDonations(auth, pharmacyId, status);
    }

    @PatchMapping("/medicine-donations/{id}/review")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicineDonationResponse reviewDonation(
            Authentication auth,
            @PathVariable UUID id,
            @Valid @RequestBody HealthcareDtos.ReviewMedicineDonationRequest request
    ) {
        return pharmacyService.reviewMedicineDonation(auth, id, request);
    }

    @PostMapping("/medicine-assistance-requests")
    @PreAuthorize("isAuthenticated()")
    public ResponseEntity<HealthcareDtos.MedicineAssistanceResponse> createAssistanceRequest(
            Authentication auth,
            @Valid @RequestBody HealthcareDtos.CreateMedicineAssistanceRequest request
    ) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(pharmacyService.createAssistanceRequest(AuthContextHelper.userId(auth), request));
    }

    @GetMapping("/medicine-assistance-requests/mine")
    @PreAuthorize("isAuthenticated()")
    public List<HealthcareDtos.MedicineAssistanceResponse> myAssistanceRequests(Authentication auth) {
        return pharmacyService.myAssistanceRequests(AuthContextHelper.userId(auth));
    }

    @GetMapping("/medicine-assistance-requests")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public List<HealthcareDtos.MedicineAssistanceResponse> listAssistanceRequests(
            Authentication auth,
            @RequestParam(required = false) String status
    ) {
        return pharmacyService.listAssistanceRequests(auth, status);
    }

    @PatchMapping("/medicine-assistance-requests/{id}/allocate")
    @PreAuthorize("hasAnyRole('PHARMACIST', 'ADMIN')")
    public HealthcareDtos.MedicineAssistanceResponse allocateAssistance(
            Authentication auth,
            @PathVariable UUID id,
            @Valid @RequestBody HealthcareDtos.AllocateAssistanceRequest request
    ) {
        return pharmacyService.allocateAssistanceRequest(auth, id, request);
    }
}
