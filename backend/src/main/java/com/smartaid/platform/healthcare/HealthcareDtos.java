package com.smartaid.platform.healthcare;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.DecimalMax;
import jakarta.validation.constraints.DecimalMin;
import jakarta.validation.constraints.Future;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.UUID;

public final class HealthcareDtos {
    private HealthcareDtos() { }

    // --- F09 Smart Pharmacy & Emergency Supplies ---
    public record CreatePharmacyRequest(
            @NotBlank @Size(max = 160) String name,
            @NotBlank @Size(max = 255) String address,
            @NotNull @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
            @NotNull @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
            @Size(max = 32) String phone,
            @Size(max = 120) String openingHours,
            Boolean emergencySuppliesAvailable
    ) { }

    public record CreateMedicineRequest(
            @NotBlank @Size(max = 160) String name,
            @Size(max = 160) String activeIngredient,
            @Size(max = 64) String dosageForm,
            @Size(max = 64) String strength,
            @Size(max = 64) String category,
            @Size(max = 120) String manufacturer,
            Boolean isEmergencySupply,
            Boolean prescriptionRequired
    ) { }

    public record UpdateInventoryRequest(
            @NotNull @Min(0) Integer stockQuantity,
            @DecimalMin("0.00") BigDecimal unitPrice
    ) { }

    public record CreateMedicineOrderRequest(
            @NotNull UUID pharmacyId,
            @NotNull UUID medicineId,
            @NotNull @Min(1) Integer quantity,
            Boolean deliveryRequested,
            @Size(max = 255) String deliveryAddress,
            @Size(max = 500) String prescriptionReference
    ) {
        public CreateMedicineOrderRequest(
                UUID pharmacyId,
                UUID medicineId,
                Integer quantity,
                Boolean deliveryRequested,
                String deliveryAddress
        ) {
            this(pharmacyId, medicineId, quantity, deliveryRequested, deliveryAddress, null);
        }
    }

    public record VerifyPrescriptionRequest(
            @NotNull Boolean approved,
            @Size(max = 500) String reason
    ) { }

    public record UpdateStatusRequest(
            @NotBlank String status,
            @Size(max = 500) String note,
            UUID bloodBankId
    ) {
        public UpdateStatusRequest(String status, String note) {
            this(status, note, null);
        }
    }

    public record CreateMedicineDonationRequest(
            @NotNull UUID pharmacyId,
            UUID medicineId,
            @NotBlank @Size(max = 160) String medicineName,
            @Size(max = 160) String activeIngredient,
            @Size(max = 64) String dosageForm,
            @Size(max = 64) String strength,
            @NotNull @Min(1) Integer quantity,
            @Size(max = 64) String batchNumber,
            @NotNull @Future LocalDate expiryDate,
            @AssertTrue boolean sealedPackagingConfirmed,
            boolean isPrescriptionMedicine
    ) { }

    public record ReviewMedicineDonationRequest(
            @NotBlank String status,
            @Size(max = 500) String rejectionReason
    ) { }

    public record CreateMedicineAssistanceRequest(
            UUID pharmacyId,
            UUID medicineId,
            @NotBlank @Size(max = 160) String requestedMedicineName,
            @NotNull @Min(1) Integer quantityRequested,
            @Size(max = 500) String prescriptionReference,
            @Size(max = 1000) String justificationNotes
    ) { }

    public record AllocateAssistanceRequest(
            UUID donationId,
            @NotBlank String status,
            @Size(max = 500) String reviewNotes
    ) { }

    public record PharmacyResponse(
            UUID id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            String openingHours,
            boolean verified,
            boolean emergencySuppliesAvailable,
            UUID ownerUserId,
            String verificationStatus,
            Instant createdAt,
            Instant updatedAt
    ) { }

    public record MedicineResponse(
            UUID id,
            String name,
            String activeIngredient,
            String dosageForm,
            String strength,
            String category,
            String manufacturer,
            boolean emergencySupply,
            boolean prescriptionRequired,
            Instant createdAt
    ) { }

    public record PharmacyInventoryResponse(
            UUID id,
            UUID pharmacyId,
            UUID medicineId,
            String medicineName,
            int stockQuantity,
            BigDecimal unitPrice,
            Instant updatedAt
    ) { }

    public record PharmacyInventoryItemResponse(
            UUID inventoryId,
            UUID pharmacyId,
            UUID medicineId,
            String medicineName,
            String activeIngredient,
            String dosageForm,
            boolean isEmergencySupply,
            boolean prescriptionRequired,
            int stockQuantity,
            BigDecimal unitPrice,
            Instant updatedAt
    ) { }

    public record MedicineOrderResponse(
            UUID id,
            UUID userId,
            UUID pharmacyId,
            UUID medicineId,
            int quantity,
            String orderStatus,
            boolean deliveryRequested,
            String deliveryAddress,
            String prescriptionReference,
            boolean prescriptionVerified,
            UUID prescriptionVerifiedBy,
            Instant prescriptionVerifiedAt,
            String rejectionReason,
            BigDecimal totalPrice,
            Instant createdAt,
            Instant updatedAt,
            String medicineName,
            String pharmacyName,
            String patientDisplayName,
            boolean prescriptionRequired,
            String trackingCode
    ) { }

    public record MedicineDonationResponse(
            UUID id,
            UUID donorUserId,
            UUID pharmacyId,
            UUID medicineId,
            String medicineName,
            String activeIngredient,
            String dosageForm,
            String strength,
            int quantity,
            int allocatedQuantity,
            int remainingQuantity,
            String batchNumber,
            LocalDate expiryDate,
            boolean sealedPackagingConfirmed,
            boolean isPrescriptionMedicine,
            String status,
            String rejectionReason,
            UUID reviewedBy,
            Instant reviewedAt,
            Instant createdAt,
            Instant updatedAt,
            String pharmacyName,
            String donorDisplayName,
            String safetyDisclaimer
    ) { }

    public record MedicineAssistanceResponse(
            UUID id,
            UUID beneficiaryUserId,
            UUID pharmacyId,
            UUID medicineId,
            String requestedMedicineName,
            int quantityRequested,
            String prescriptionReference,
            String justificationNotes,
            String status,
            UUID allocatedDonationId,
            UUID reviewedBy,
            String reviewNotes,
            Instant createdAt,
            Instant updatedAt,
            String pharmacyName,
            String beneficiaryDisplayName
    ) { }

    // --- F11 Smart Blood Bank ---
    public record CreateBloodBankRequest(
            @NotBlank @Size(max = 160) String name,
            @NotBlank @Size(max = 255) String address,
            @NotNull @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
            @NotNull @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
            @Size(max = 32) String phone
    ) { }

    public record UpdateBloodInventoryRequest(@NotNull @Min(0) Integer unitsAvailable) { }

    public record CreateBloodRequest(
            UUID bloodBankId,
            UUID incidentId,
            @NotBlank String bloodGroup,
            @NotNull @Min(1) Integer unitsRequested,
            String urgency
    ) { }

    public record BloodDonorProfileRequest(
            @NotBlank String reportedBloodGroup,
            @NotNull Boolean available,
            LocalDate lastDonationDate,
            @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
            @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
            @AssertTrue boolean eligibilityDisclaimerAccepted,
            @Size(max = 500) String notes
    ) { }

    public record CreateBloodDonationOfferRequest(
            UUID bloodBankId,
            UUID bloodRequestId,
            @NotBlank String reportedBloodGroup,
            @NotNull @Min(1) @Max(2) Integer unitsOffered,
            Instant appointmentAt
    ) { }

    public record UpdateBloodOfferStatusRequest(
            @NotBlank String status,
            Instant appointmentAt,
            @Size(max = 500) String staffNotes,
            Boolean creditInventory
    ) { }

    public record BloodBankResponse(
            UUID id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            boolean verified,
            UUID ownerUserId,
            String verificationStatus,
            Instant createdAt,
            Instant updatedAt
    ) { }

    public record BloodInventoryResponse(
            UUID id,
            UUID bloodBankId,
            String bloodGroup,
            int unitsAvailable,
            Instant updatedAt,
            String bloodBankName
    ) { }

    public record BloodRequestResponse(
            UUID id,
            UUID requesterId,
            UUID bloodBankId,
            UUID incidentId,
            String bloodGroup,
            int unitsRequested,
            String urgency,
            String status,
            boolean inventoryDeducted,
            UUID reviewedBy,
            Instant reviewedAt,
            String rejectionReason,
            Instant createdAt,
            Instant updatedAt,
            String bloodBankName,
            String requesterDisplayName
    ) { }

    public record BloodDonorProfileResponse(
            UUID userId,
            String reportedBloodGroup,
            boolean available,
            LocalDate lastDonationDate,
            Double latitude,
            Double longitude,
            boolean eligibilityDisclaimerAccepted,
            String notes,
            Instant createdAt,
            Instant updatedAt,
            String preliminaryDisclaimer
    ) { }

    public record BloodDonationOfferResponse(
            UUID id,
            UUID donorUserId,
            UUID bloodBankId,
            UUID bloodRequestId,
            String reportedBloodGroup,
            int unitsOffered,
            String status,
            Instant appointmentAt,
            String staffNotes,
            UUID verifiedBy,
            Instant createdAt,
            Instant updatedAt,
            String bloodBankName,
            String donorDisplayName
    ) { }

    public record MatchingDonorSummary(
            String candidateLabel,
            String reportedBloodGroup,
            boolean exactGroupMatch,
            LocalDate lastDonationDate,
            Double distanceKm
    ) { }

    public record MatchingDonorsResponse(
            UUID bloodRequestId,
            String requestedBloodGroup,
            List<String> compatibleDonorGroups,
            int totalEligibleDonors,
            Map<String, Long> countsByBloodGroup,
            List<MatchingDonorSummary> donors,
            String preliminaryMatchDisclaimer
    ) { }

    // --- F10 Smart Lab ---
    public record CreateLaboratoryRequest(
            @NotBlank @Size(max = 160) String name,
            @NotBlank @Size(max = 255) String address,
            @NotNull @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
            @NotNull @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
            @Size(max = 32) String phone
    ) { }

    public record CreateLabServiceRequest(
            @NotBlank @Size(max = 160) String serviceName,
            @Size(max = 64) String category,
            @Min(1) Integer turnaroundHours,
            @DecimalMin("0.00") BigDecimal price,
            @Size(max = 1000) String preparationInstructions,
            Boolean available,
            Boolean homeCollectionSupported,
            @Size(max = 64) String sampleType
    ) {
        public CreateLabServiceRequest(String serviceName, String category, Integer turnaroundHours, BigDecimal price) {
            this(serviceName, category, turnaroundHours, price, null, true, false, null);
        }
    }

    public record UpdateLabServiceRequest(
            @Size(max = 160) String serviceName,
            @Size(max = 64) String category,
            @Min(1) Integer turnaroundHours,
            @DecimalMin("0.00") BigDecimal price,
            @Size(max = 1000) String preparationInstructions,
            Boolean available,
            Boolean homeCollectionSupported,
            @Size(max = 64) String sampleType
    ) { }

    public record CreateLabAppointmentRequest(
            @NotNull UUID laboratoryId,
            @NotNull UUID labServiceId,
            Instant scheduledAt,
            Boolean homeCollection,
            @Size(max = 255) String collectionAddress
    ) {
        public CreateLabAppointmentRequest(UUID laboratoryId, UUID labServiceId, Instant scheduledAt) {
            this(laboratoryId, labServiceId, scheduledAt, false, null);
        }
    }

    public record SubmitLabResultRequest(
            @NotBlank String resultSummary,
            Map<String, Object> resultMetrics,
            @Size(max = 500) String resultFileUrl
    ) {
        public SubmitLabResultRequest(String resultSummary) {
            this(resultSummary, null, null);
        }
    }

    public record LaboratoryResponse(
            UUID id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            boolean verified,
            UUID ownerUserId,
            String verificationStatus,
            Instant createdAt,
            Instant updatedAt
    ) { }

    public record LabServiceResponse(
            UUID id,
            UUID laboratoryId,
            String serviceName,
            String category,
            Integer turnaroundHours,
            BigDecimal price,
            String preparationInstructions,
            boolean available,
            boolean homeCollectionSupported,
            String sampleType,
            String labName
    ) { }

    public record LabAppointmentResponse(
            UUID id,
            UUID userId,
            UUID laboratoryId,
            UUID labServiceId,
            Instant scheduledAt,
            String status,
            String resultSummary,
            boolean homeCollection,
            String collectionAddress,
            String resultFileUrl,
            Map<String, Object> resultMetrics,
            String clinicianDisclaimer,
            UUID verifiedBy,
            Instant completedAt,
            Instant createdAt,
            Instant updatedAt,
            String labName,
            String serviceName,
            String patientDisplayName
    ) { }

    public record LabReportResponse(
            UUID appointmentId,
            String status,
            String resultSummary,
            Map<String, Object> resultMetrics,
            String resultFileUrl,
            String clinicianDisclaimer,
            Instant completedAt,
            Instant updatedAt,
            String labName,
            String serviceName
    ) { }

    // --- F12 Smart Medical Services ---
    public record CreateMedicalProviderRequest(
            @NotBlank @Size(max = 160) String name,
            @NotBlank @Size(max = 64) String providerType,
            @Size(max = 120) String specialty,
            @NotBlank @Size(max = 255) String address,
            @NotNull @DecimalMin("-90.0") @DecimalMax("90.0") Double latitude,
            @NotNull @DecimalMin("-180.0") @DecimalMax("180.0") Double longitude,
            @Size(max = 32) String phone,
            Boolean telemedicineEnabled
    ) { }

    public record CreateProviderAppointmentRequest(
            @NotNull UUID providerId,
            Instant scheduledAt,
            String appointmentType,
            String chiefComplaint
    ) { }

    public record DoctorDutyRequest(
            @NotNull Boolean onDuty,
            Boolean telemedicineEnabled
    ) { }

    public record MedicalProviderResponse(
            UUID id,
            String name,
            String providerType,
            String specialty,
            String address,
            double latitude,
            double longitude,
            String phone,
            boolean verified,
            boolean telemedicineEnabled,
            UUID ownerUserId,
            boolean onDuty,
            BigDecimal consultationFee,
            String bio,
            Instant createdAt,
            Instant updatedAt
    ) { }

    public record ProviderAppointmentResponse(
            UUID id,
            UUID userId,
            UUID providerId,
            Instant scheduledAt,
            String appointmentType,
            String status,
            String chiefComplaint,
            Instant createdAt,
            Instant updatedAt,
            String providerName,
            String specialty,
            String patientDisplayName
    ) { }

    public record DoctorCaseItem(
            UUID incidentId,
            String emergencyType,
            String status,
            String priority,
            String triageTag,
            double latitude,
            double longitude,
            UUID assignedHospitalId,
            String assignedHospitalName,
            UUID assignedAmbulanceId,
            Integer etaToHospitalMinutes,
            Instant createdAt,
            UUID handoverId,
            String handoverStatus,
            String triageSummary,
            String vitalSigns,
            String allergyAlerts,
            Instant handoverTransferredAt
    ) { }

    public record DoctorCasesResponse(
            UUID doctorUserId,
            UUID providerId,
            String providerName,
            boolean onDuty,
            boolean telemedicineEnabled,
            List<DoctorCaseItem> cases
    ) { }

    // --- F13 Smart Medical Delivery ---
    public record CreateDeliveryRequest(
            @NotNull UUID orderId,
            String courierName,
            String courierPhone,
            Integer etaMinutes,
            String pickupAddress,
            String deliveryAddress
    ) { }

    public record DeliveryTelemetryRequest(
            Integer etaMinutes,
            String deliveryStatus
    ) { }

    public record MedicalDeliveryResponse(
            UUID id,
            UUID orderId,
            String trackingCode,
            String courierName,
            String courierPhone,
            String deliveryStatus,
            Integer etaMinutes,
            String pickupAddress,
            String deliveryAddress,
            Instant deliveredAt,
            Instant createdAt,
            Instant updatedAt,
            UUID pharmacyId,
            String pharmacyName,
            String medicineName
    ) { }

    // --- F15 Smart Medical Handover ---
    public record CreateHandoverRequest(
            @NotNull UUID incidentId,
            @NotNull UUID receivingHospitalId,
            String triageSummary,
            String vitalSigns,
            String interventionsAdministered,
            String allergyAlerts,
            String medicationNotes
    ) { }

    public record AcknowledgeHandoverRequest(@NotBlank String receivingStaffName) { }

    public record MedicalHandoverResponse(
            UUID id,
            UUID incidentId,
            UUID emsResponderId,
            UUID receivingHospitalId,
            String receivingStaffName,
            String triageSummary,
            String vitalSigns,
            String interventionsAdministered,
            String allergyAlerts,
            String medicationNotes,
            String handoverStatus,
            Instant transferredAt,
            Instant acknowledgedAt,
            UUID acknowledgedBy,
            UUID assignedDoctorId,
            String handoverNotes,
            Instant createdAt,
            String receivingHospitalName,
            String emsResponderName
    ) { }
}
