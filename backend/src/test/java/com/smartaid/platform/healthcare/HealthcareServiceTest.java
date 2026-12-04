package com.smartaid.platform.healthcare;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.EmergencyNotificationService;
import com.smartaid.platform.incident.EmergencyType;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import java.lang.reflect.Field;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.http.HttpStatus;
import org.springframework.mock.web.MockMultipartFile;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

class HealthcareServiceTest {
    @TempDir
    Path tempDir;

    private PharmacyRepository pharmacies;
    private MedicineRepository medicines;
    private PharmacyInventoryRepository pharmacyInventories;
    private MedicineOrderRepository medicineOrders;
    private MedicalDeliveryRepository medicalDeliveries;
    private MedicineDonationRepository medicineDonations;
    private MedicineAssistanceRequestRepository assistanceRequests;
    private BloodBankRepository bloodBanks;
    private BloodInventoryRepository bloodInventories;
    private BloodRequestRepository bloodRequests;
    private BloodDonorProfileRepository donorProfiles;
    private BloodDonationOfferRepository donationOffers;
    private LaboratoryRepository laboratories;
    private LabServiceRepository labServices;
    private LabAppointmentRepository labAppointments;
    private MedicalProviderRepository medicalProviders;
    private ProviderAppointmentRepository providerAppointments;
    private MedicalHandoverRepository medicalHandovers;
    private HospitalPartnerRequestRepository hospitalPartnerRequests;
    private IncidentRepository incidents;
    private HospitalRepository hospitals;
    private UserAccountRepository users;
    private AuditService audit;
    private HealthcareNotificationService healthcareNotifications;
    private EmergencyNotificationService emergencyNotifications;
    private MedicineDonationExpiryHelper expiryHelper;
    private OrganizationAccessGuard orgGuard;

    private PharmacyService pharmacyService;
    private BloodBankService bloodBankService;
    private LaboratoryService laboratoryService;
    private MedicalProviderService medicalProviderService;
    private MedicalDeliveryService medicalDeliveryService;
    private MedicalHandoverService medicalHandoverService;

    @BeforeEach
    void setUp() {
        pharmacies = mock(PharmacyRepository.class);
        medicines = mock(MedicineRepository.class);
        pharmacyInventories = mock(PharmacyInventoryRepository.class);
        medicineOrders = mock(MedicineOrderRepository.class);
        medicalDeliveries = mock(MedicalDeliveryRepository.class);
        medicineDonations = mock(MedicineDonationRepository.class);
        assistanceRequests = mock(MedicineAssistanceRequestRepository.class);
        bloodBanks = mock(BloodBankRepository.class);
        bloodInventories = mock(BloodInventoryRepository.class);
        bloodRequests = mock(BloodRequestRepository.class);
        donorProfiles = mock(BloodDonorProfileRepository.class);
        donationOffers = mock(BloodDonationOfferRepository.class);
        laboratories = mock(LaboratoryRepository.class);
        labServices = mock(LabServiceRepository.class);
        labAppointments = mock(LabAppointmentRepository.class);
        medicalProviders = mock(MedicalProviderRepository.class);
        providerAppointments = mock(ProviderAppointmentRepository.class);
        medicalHandovers = mock(MedicalHandoverRepository.class);
        hospitalPartnerRequests = mock(HospitalPartnerRequestRepository.class);
        incidents = mock(IncidentRepository.class);
        hospitals = mock(HospitalRepository.class);
        users = mock(UserAccountRepository.class);
        audit = mock(AuditService.class);
        healthcareNotifications = mock(HealthcareNotificationService.class);
        emergencyNotifications = mock(EmergencyNotificationService.class);
        expiryHelper = mock(MedicineDonationExpiryHelper.class);

        orgGuard = new OrganizationAccessGuard(
                hospitalPartnerRequests, pharmacies, bloodBanks, laboratories, medicalProviders
        );

        pharmacyService = new PharmacyService(
                pharmacies, medicines, pharmacyInventories, medicineOrders,
                medicalDeliveries, medicineDonations, assistanceRequests,
                users, orgGuard, audit, expiryHelper, healthcareNotifications
        );
        bloodBankService = new BloodBankService(
                bloodBanks, bloodInventories, bloodRequests, donorProfiles, donationOffers,
                users, orgGuard, audit, healthcareNotifications
        );
        laboratoryService = new LaboratoryService(
                laboratories, labServices, labAppointments, users, orgGuard, audit,
                healthcareNotifications, tempDir.toString()
        );
        medicalProviderService = new MedicalProviderService(
                medicalProviders, providerAppointments, incidents, medicalHandovers,
                hospitals, users, orgGuard, audit, healthcareNotifications
        );
        medicalDeliveryService = new MedicalDeliveryService(
                medicalDeliveries, medicineOrders, pharmacies, medicines,
                orgGuard, audit, healthcareNotifications
        );
        medicalHandoverService = new MedicalHandoverService(
                medicalHandovers, incidents, hospitals, users,
                orgGuard, audit, emergencyNotifications
        );
    }

    private Authentication auth(UUID userId, String... roles) {
        return new UsernamePasswordAuthenticationToken(
                userId,
                null,
                java.util.Arrays.stream(roles).map(r -> new SimpleGrantedAuthority("ROLE_" + r)).toList()
        );
    }

    private void setId(Object entity, UUID id) throws Exception {
        Field idField = entity.getClass().getDeclaredField("id");
        idField.setAccessible(true);
        idField.set(entity, id);
    }

    @Test
    void placeMedicineOrder_blocks_prescription_only_without_reference_and_queues_with_reference() throws Exception {
        UUID userId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID medId = UUID.randomUUID();
        Pharmacy pharmacy = new Pharmacy("Test Pharmacy", "123 St", 30.0, 31.0, "123", "24/7", true, true);
        setId(pharmacy, pharmacyId);
        Medicine rxMed = new Medicine("Amoxicillin", "Amoxicillin", "Capsule", false, true);
        setId(rxMed, medId);
        PharmacyInventory inv = new PharmacyInventory(pharmacyId, medId, 10, BigDecimal.valueOf(80));

        when(pharmacies.findById(pharmacyId)).thenReturn(Optional.of(pharmacy));
        when(medicines.findById(medId)).thenReturn(Optional.of(rxMed));
        when(pharmacyInventories.findByPharmacyIdAndMedicineIdForUpdate(pharmacyId, medId)).thenReturn(Optional.of(inv));
        when(medicineOrders.save(any(MedicineOrder.class))).thenAnswer(i -> {
            MedicineOrder order = i.getArgument(0);
            setId(order, UUID.randomUUID());
            return order;
        });

        // Blank/null prescriptionReference -> 403 PRESCRIPTION_REQUIRED
        ApiException ex = assertThrows(ApiException.class, () -> pharmacyService.placeMedicineOrder(
                userId, new HealthcareDtos.CreateMedicineOrderRequest(pharmacyId, medId, 1, false, null)));
        assertEquals(HttpStatus.FORBIDDEN, ex.status());
        assertEquals("PRESCRIPTION_REQUIRED", ex.code());

        // With prescriptionReference -> RX_PENDING without deducting stock
        HealthcareDtos.MedicineOrderResponse rxOrder = pharmacyService.placeMedicineOrder(
                userId, new HealthcareDtos.CreateMedicineOrderRequest(pharmacyId, medId, 2, false, null, "RX-2026-991"));
        assertEquals("RX_PENDING", rxOrder.orderStatus());
        assertFalse(rxOrder.prescriptionVerified());
        assertEquals(10, inv.getStockQuantity());
        verify(healthcareNotifications).notifyMedicineOrderCreated(any(MedicineOrder.class), eq(userId));
    }

    @Test
    void verifyPrescription_approves_rx_pending_order_and_atomically_decrements_stock() throws Exception {
        UUID pharmacistId = UUID.randomUUID();
        UUID patientId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID medId = UUID.randomUUID();
        UUID orderId = UUID.randomUUID();

        Pharmacy pharmacy = new Pharmacy("Nile Pharmacy", "14 Tahrir", 30.0, 31.0, "123", "24/7", true, true);
        setId(pharmacy, pharmacyId);
        Medicine rxMed = new Medicine("Amoxicillin", "Amoxicillin", "Capsule", false, true);
        setId(rxMed, medId);
        PharmacyInventory inv = new PharmacyInventory(pharmacyId, medId, 5, BigDecimal.valueOf(80));
        MedicineOrder rxOrder = new MedicineOrder(patientId, pharmacyId, medId, 2, true, "Dokki St");
        setId(rxOrder, orderId);
        rxOrder.setOrderStatus("RX_PENDING");
        rxOrder.setPrescriptionReference("RX-2026-100");

        when(medicineOrders.findById(orderId)).thenReturn(Optional.of(rxOrder));
        when(pharmacies.existsByIdAndOwnerUserId(pharmacyId, pharmacistId)).thenReturn(true);
        when(pharmacies.findById(pharmacyId)).thenReturn(Optional.of(pharmacy));
        when(medicines.findById(medId)).thenReturn(Optional.of(rxMed));
        when(pharmacyInventories.findByPharmacyIdAndMedicineIdForUpdate(pharmacyId, medId)).thenReturn(Optional.of(inv));
        when(medicineOrders.save(any(MedicineOrder.class))).thenAnswer(i -> i.getArgument(0));

        // Direct status skip from RX_PENDING is rejected
        ApiException skipEx = assertThrows(ApiException.class, () -> pharmacyService.updateMedicineOrderStatus(
                auth(pharmacistId, "PHARMACIST"), orderId, new HealthcareDtos.UpdateStatusRequest("DISPENSED", null)));
        assertEquals(HttpStatus.CONFLICT, skipEx.status());

        HealthcareDtos.MedicineOrderResponse verified = pharmacyService.verifyPrescription(
                auth(pharmacistId, "PHARMACIST"), orderId, new HealthcareDtos.VerifyPrescriptionRequest(true, "Verified Rx"));
        assertEquals("APPROVED", verified.orderStatus());
        assertTrue(verified.prescriptionVerified());
        assertEquals(3, inv.getStockQuantity());
        verify(medicalDeliveries).save(any(MedicalDelivery.class));
        verify(healthcareNotifications).notifyMedicineOrderUpdated(any(MedicineOrder.class), eq(pharmacistId), eq("APPROVED"));
    }

    @Test
    void placeMedicineOrder_otc_deducts_stock_and_creates_delivery_when_requested() throws Exception {
        UUID userId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID medId = UUID.randomUUID();
        Pharmacy pharmacy = new Pharmacy("Nile Pharmacy", "14 Tahrir", 30.0, 31.0, "123", "24/7", true, true);
        setId(pharmacy, pharmacyId);
        Medicine gauze = new Medicine("Compression Gauze", "Cotton", "Roll", true, false);
        setId(gauze, medId);
        PharmacyInventory inv = new PharmacyInventory(pharmacyId, medId, 10, BigDecimal.valueOf(45));

        when(pharmacies.findById(pharmacyId)).thenReturn(Optional.of(pharmacy));
        when(medicines.findById(medId)).thenReturn(Optional.of(gauze));
        when(pharmacyInventories.findByPharmacyIdAndMedicineIdForUpdate(pharmacyId, medId)).thenReturn(Optional.of(inv));
        when(medicalDeliveries.save(any(MedicalDelivery.class))).thenAnswer(i -> i.getArgument(0));
        when(medicineOrders.save(any(MedicineOrder.class))).thenAnswer(i -> {
            MedicineOrder order = i.getArgument(0);
            setId(order, UUID.randomUUID());
            return order;
        });

        HealthcareDtos.MedicineOrderResponse order = pharmacyService.placeMedicineOrder(
                userId, new HealthcareDtos.CreateMedicineOrderRequest(pharmacyId, medId, 3, true, "Zamalek St 5"));

        assertEquals(7, inv.getStockQuantity());
        assertEquals("PLACED", order.orderStatus());
        assertEquals("Nile Pharmacy", order.pharmacyName());
        assertEquals("Compression Gauze", order.medicineName());
        verify(medicalDeliveries).save(any(MedicalDelivery.class));
        verify(audit).record(eq(userId), eq("MEDICINE_ORDER_PLACED"), eq("MEDICINE_ORDER"), any());
    }

    @Test
    void allocateAssistanceRequest_blocks_expired_donation_and_requires_rx_and_ownership() throws Exception {
        UUID pharmacistId = UUID.randomUUID();
        UUID otherPharmacistId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID donationId = UUID.randomUUID();
        UUID reqId = UUID.randomUUID();
        UUID beneficiaryId = UUID.randomUUID();
        UUID donorId = UUID.randomUUID();

        MedicineDonation expiredLot = new MedicineDonation(
                donorId, pharmacyId, null, "Paracetamol", "Acetaminophen", "Tablet", "500mg",
                10, "BATCH-1", LocalDate.now().minusDays(1), true, false
        );
        setId(expiredLot, donationId);
        expiredLot.setStatus("APPROVED_STOCKED");

        MedicineAssistanceRequest req = new MedicineAssistanceRequest(
                beneficiaryId, pharmacyId, null, "Paracetamol", 2, null, "Need support"
        );
        setId(req, reqId);

        when(assistanceRequests.findById(reqId)).thenReturn(Optional.of(req));
        when(medicineDonations.findByIdForUpdate(donationId)).thenReturn(Optional.of(expiredLot));
        when(pharmacies.existsByIdAndOwnerUserId(pharmacyId, pharmacistId)).thenReturn(true);
        when(pharmacies.existsByIdAndOwnerUserId(pharmacyId, otherPharmacistId)).thenReturn(false);

        // Cross-pharmacy ownership check
        ApiException deniedEx = assertThrows(ApiException.class, () -> pharmacyService.allocateAssistanceRequest(
                auth(otherPharmacistId, "PHARMACIST"), reqId,
                new HealthcareDtos.AllocateAssistanceRequest(donationId, "ALLOCATED", "ok")));
        assertEquals(HttpStatus.FORBIDDEN, deniedEx.status());

        // Expired donation triggers REQUIRES_NEW EXPIRED_BLOCKED persistence and 409 DONATION_EXPIRED
        ApiException expiredEx = assertThrows(ApiException.class, () -> pharmacyService.allocateAssistanceRequest(
                auth(pharmacistId, "PHARMACIST"), reqId,
                new HealthcareDtos.AllocateAssistanceRequest(donationId, "ALLOCATED", "ok")));
        assertEquals(HttpStatus.CONFLICT, expiredEx.status());
        assertEquals("DONATION_EXPIRED", expiredEx.code());
        verify(expiryHelper).markExpiredBlocked(eq(donationId), eq(pharmacistId), any());

        // Valid future Rx lot without prescriptionReference -> 403 PRESCRIPTION_REQUIRED
        MedicineDonation validRxLot = new MedicineDonation(
                donorId, pharmacyId, null, "Insulin", "Insulin", "Pen", "100IU",
                5, "BATCH-2", LocalDate.now().plusMonths(6), true, true
        );
        setId(validRxLot, donationId);
        validRxLot.setStatus("APPROVED_STOCKED");
        when(medicineDonations.findByIdForUpdate(donationId)).thenReturn(Optional.of(validRxLot));

        ApiException rxEx = assertThrows(ApiException.class, () -> pharmacyService.allocateAssistanceRequest(
                auth(pharmacistId, "PHARMACIST"), reqId,
                new HealthcareDtos.AllocateAssistanceRequest(donationId, "ALLOCATED", "ok")));
        assertEquals(HttpStatus.FORBIDDEN, rxEx.status());
        assertEquals("PRESCRIPTION_REQUIRED", rxEx.code());

        // Valid future OTC lot allocates atomically and notifies beneficiary + donor
        MedicineDonation validOtcLot = new MedicineDonation(
                donorId, pharmacyId, null, "Paracetamol", "Acetaminophen", "Tablet", "500mg",
                5, "BATCH-3", LocalDate.now().plusMonths(6), true, false
        );
        setId(validOtcLot, donationId);
        validOtcLot.setStatus("APPROVED_STOCKED");
        when(medicineDonations.findByIdForUpdate(donationId)).thenReturn(Optional.of(validOtcLot));
        when(medicineDonations.save(any(MedicineDonation.class))).thenAnswer(i -> i.getArgument(0));
        when(assistanceRequests.save(any(MedicineAssistanceRequest.class))).thenAnswer(i -> i.getArgument(0));

        HealthcareDtos.MedicineAssistanceResponse allocated = pharmacyService.allocateAssistanceRequest(
                auth(pharmacistId, "PHARMACIST"), reqId,
                new HealthcareDtos.AllocateAssistanceRequest(donationId, "ALLOCATED", "Allocated 2 boxes"));
        assertEquals("ALLOCATED", allocated.status());
        assertEquals(2, validOtcLot.getAllocatedQuantity());
        assertEquals("APPROVED_STOCKED", validOtcLot.getStatus());
        verify(healthcareNotifications).notifyMedicineAssistanceUpdated(any(), eq(validOtcLot), eq(pharmacistId));
    }

    @Test
    void createBloodRequest_rejects_invalid_blood_group_and_updateStatus_deducts_stock_once() throws Exception {
        UUID userId = UUID.randomUUID();
        UUID staffId = UUID.randomUUID();
        UUID bankId = UUID.randomUUID();
        UUID reqId = UUID.randomUUID();

        ApiException ex = assertThrows(ApiException.class, () -> bloodBankService.createBloodRequest(
                userId, new HealthcareDtos.CreateBloodRequest(null, null, "Z+", 2, "URGENT")));
        assertEquals(HttpStatus.BAD_REQUEST, ex.status());
        assertEquals("INVALID_BLOOD_GROUP", ex.code());

        BloodBank bank = new BloodBank("Central Blood Bank", "Dokki", 30.0, 31.0, "555", true);
        setId(bank, bankId);
        BloodRequest req = new BloodRequest(userId, null, null, "O-", 2, "URGENT");
        setId(req, reqId);
        BloodInventory inv = new BloodInventory(bankId, "O-", 5);

        when(bloodRequests.findById(reqId)).thenReturn(Optional.of(req));
        when(bloodBanks.findByOwnerUserId(staffId)).thenReturn(List.of(bank));
        when(bloodBanks.existsByIdAndOwnerUserId(bankId, staffId)).thenReturn(true);
        when(bloodBanks.findAllById(any())).thenReturn(List.of(bank));
        when(bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCaseForUpdate(bankId, "O-")).thenReturn(Optional.of(inv));
        when(bloodRequests.save(any(BloodRequest.class))).thenAnswer(i -> i.getArgument(0));

        HealthcareDtos.BloodRequestResponse allocated = bloodBankService.updateBloodRequestStatus(
                auth(staffId, "BLOOD_BANK_STAFF"), reqId,
                new HealthcareDtos.UpdateStatusRequest("ALLOCATED", "Allocated from Central"));
        assertEquals("ALLOCATED", allocated.status());
        assertEquals(bankId, allocated.bloodBankId());
        assertTrue(allocated.inventoryDeducted());
        assertEquals(3, inv.getUnitsAvailable());

        // Subsequent DISPATCHED -> FULFILLED must NOT deduct inventory a second time
        bloodBankService.updateBloodRequestStatus(
                auth(staffId, "BLOOD_BANK_STAFF"), reqId,
                new HealthcareDtos.UpdateStatusRequest("DISPATCHED", null));
        HealthcareDtos.BloodRequestResponse fulfilled = bloodBankService.updateBloodRequestStatus(
                auth(staffId, "BLOOD_BANK_STAFF"), reqId,
                new HealthcareDtos.UpdateStatusRequest("FULFILLED", null));
        assertEquals("FULFILLED", fulfilled.status());
        assertEquals(3, inv.getUnitsAvailable());
    }

    @Test
    void bloodDonorOffers_and_matchingDonors_respect_abo_compatibility_and_credit_inventory() throws Exception {
        UUID staffId = UUID.randomUUID();
        UUID donorId = UUID.randomUUID();
        UUID bankId = UUID.randomUUID();
        UUID reqId = UUID.randomUUID();
        UUID offerId = UUID.randomUUID();

        BloodBank bank = new BloodBank("Central Blood Bank", "Dokki", 30.0, 31.0, "555", true);
        setId(bank, bankId);
        BloodRequest req = new BloodRequest(UUID.randomUUID(), bankId, null, "A-", 1, "URGENT");
        setId(req, reqId);
        BloodDonorProfile oNegDonor = new BloodDonorProfile(donorId, "O-", true, true);
        oNegDonor.setLatitude(30.05);
        oNegDonor.setLongitude(31.21);

        when(bloodRequests.findById(reqId)).thenReturn(Optional.of(req));
        when(bloodBanks.existsByIdAndOwnerUserId(bankId, staffId)).thenReturn(true);
        when(bloodBanks.findById(bankId)).thenReturn(Optional.of(bank));
        when(donorProfiles.findByAvailableTrueAndEligibilityDisclaimerAcceptedTrueAndReportedBloodGroupIn(List.of("O-", "A-")))
                .thenReturn(List.of(oNegDonor));

        HealthcareDtos.MatchingDonorsResponse matches = bloodBankService.getMatchingDonors(
                auth(staffId, "BLOOD_BANK_STAFF"), reqId);
        assertEquals(1, matches.totalEligibleDonors());
        assertEquals("Compatible Donor #1", matches.donors().get(0).candidateLabel());
        assertTrue(matches.preliminaryMatchDisclaimer().contains("Preliminary ABO/Rh"));

        // Completing offer with creditInventory=true increments BloodInventory
        BloodDonationOffer offer = new BloodDonationOffer(donorId, bankId, reqId, "O-", 2, Instant.now());
        setId(offer, offerId);
        BloodInventory inv = new BloodInventory(bankId, "O-", 4);
        when(donationOffers.findById(offerId)).thenReturn(Optional.of(offer));
        when(bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCaseForUpdate(bankId, "O-")).thenReturn(Optional.of(inv));
        when(donationOffers.save(any(BloodDonationOffer.class))).thenAnswer(i -> i.getArgument(0));
        when(bloodBanks.findAllById(any())).thenReturn(List.of(bank));

        HealthcareDtos.BloodDonationOfferResponse completed = bloodBankService.updateDonationOfferStatus(
                auth(staffId, "BLOOD_BANK_STAFF"), offerId,
                new HealthcareDtos.UpdateBloodOfferStatusRequest("COMPLETED", null, "Screened & collected", true));
        assertEquals("COMPLETED", completed.status());
        assertEquals(6, inv.getUnitsAvailable());
        verify(healthcareNotifications).notifyBloodDonationConfirmed(any(), eq(staffId));
    }

    @Test
    void updateBloodInventory_normalizes_blood_group_and_enforces_ownership() throws Exception {
        UUID staffId = UUID.randomUUID();
        UUID otherStaffId = UUID.randomUUID();
        UUID bankId = UUID.randomUUID();
        BloodBank bank = new BloodBank("Central Blood Bank", "Dokki", 30.0, 31.0, "555", true);
        setId(bank, bankId);
        when(bloodBanks.findById(bankId)).thenReturn(Optional.of(bank));
        when(bloodBanks.existsByIdAndOwnerUserId(bankId, staffId)).thenReturn(true);
        when(bloodBanks.existsByIdAndOwnerUserId(bankId, otherStaffId)).thenReturn(false);
        when(bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCase(bankId, "O-")).thenReturn(Optional.empty());
        when(bloodInventories.save(any(BloodInventory.class))).thenAnswer(i -> i.getArgument(0));

        assertThrows(ApiException.class, () -> bloodBankService.updateBloodInventory(
                auth(otherStaffId, "BLOOD_BANK_STAFF"), bankId, "O-", 10));

        HealthcareDtos.BloodInventoryResponse saved = bloodBankService.updateBloodInventory(
                auth(staffId, "BLOOD_BANK_STAFF"), bankId, " o- ", 15);
        assertEquals("O-", saved.bloodGroup());
        assertEquals(15, saved.unitsAvailable());
        verify(audit).record(eq(staffId), eq("BLOOD_INVENTORY_UPDATED"), eq("BLOOD_INVENTORY"), any());
    }

    @Test
    void labWorkflow_enforces_home_collection_access_and_safe_result_file_storage() throws Exception {
        UUID patientA = UUID.randomUUID();
        UUID patientB = UUID.randomUUID();
        UUID labStaffId = UUID.randomUUID();
        UUID labId = UUID.randomUUID();
        UUID svcId = UUID.randomUUID();
        UUID appId = UUID.randomUUID();

        Laboratory lab = new Laboratory("Cairo Lab", "Dokki", 30.0, 31.0, "123", true);
        setId(lab, labId);
        LabServiceEntity cbc = new LabServiceEntity(labId, "CBC", "CBC", 4, BigDecimal.valueOf(150));
        setId(cbc, svcId);
        cbc.setHomeCollectionSupported(false);

        when(laboratories.findById(labId)).thenReturn(Optional.of(lab));
        when(labServices.findById(svcId)).thenReturn(Optional.of(cbc));
        when(laboratories.existsByIdAndOwnerUserId(labId, labStaffId)).thenReturn(true);

        // Home collection rejected when unsupported
        ApiException homeEx = assertThrows(ApiException.class, () -> laboratoryService.bookLabAppointment(
                patientA, new HealthcareDtos.CreateLabAppointmentRequest(labId, svcId, Instant.now(), true, "Dokki")));
        assertEquals(HttpStatus.BAD_REQUEST, homeEx.status());
        assertEquals("HOME_COLLECTION_UNSUPPORTED", homeEx.code());

        LabAppointment app = new LabAppointment(patientA, labId, svcId, Instant.now());
        setId(app, appId);
        when(labAppointments.findById(appId)).thenReturn(Optional.of(app));
        when(labAppointments.save(any(LabAppointment.class))).thenAnswer(i -> i.getArgument(0));

        // Cross-patient access denied
        ApiException crossEx = assertThrows(ApiException.class, () -> laboratoryService.getLabAppointment(
                auth(patientB, "USER"), appId));
        assertEquals(HttpStatus.FORBIDDEN, crossEx.status());

        // Reject invalid MIME type
        MockMultipartFile exe = new MockMultipartFile("file", "bad.exe", "application/octet-stream", "MZ".getBytes(StandardCharsets.UTF_8));
        ApiException mimeEx = assertThrows(ApiException.class, () -> laboratoryService.uploadLabResultFile(
                auth(labStaffId, "LAB_STAFF"), appId, exe));
        assertEquals(HttpStatus.UNSUPPORTED_MEDIA_TYPE, mimeEx.status());

        // Upload valid PDF
        byte[] pdfBytes = "%PDF-1.4\n1 0 obj\n<<>>\nendobj\n".getBytes(StandardCharsets.US_ASCII);
        MockMultipartFile pdf = new MockMultipartFile("file", "../../evil.pdf", "application/pdf", pdfBytes);
        HealthcareDtos.LabAppointmentResponse uploaded = laboratoryService.uploadLabResultFile(
                auth(labStaffId, "LAB_STAFF"), appId, pdf);
        assertEquals("/api/lab-appointments/" + appId + "/result-file", uploaded.resultFileUrl());
        assertNotNull(uploaded.clinicianDisclaimer());
        verify(healthcareNotifications).notifyLabResultAvailable(any(LabAppointment.class), eq(labStaffId));

        // Download authorized for patientA, forbidden for patientB
        LaboratoryService.LoadedResultFile loaded = laboratoryService.downloadLabResultFile(auth(patientA, "USER"), appId);
        assertEquals("lab-result-" + appId + ".pdf", loaded.downloadFilename());
        assertThrows(ApiException.class, () -> laboratoryService.downloadLabResultFile(auth(patientB, "USER"), appId));

        // Direct PUT /result from BOOKED transitions to COMPLETED with non-diagnostic disclaimer
        HealthcareDtos.LabAppointmentResponse completed = laboratoryService.submitLabResult(
                auth(labStaffId, "LAB_STAFF"), appId,
                new HealthcareDtos.SubmitLabResultRequest("WBC 6.5", Map.of("wbc", 6.5), null));
        assertEquals("COMPLETED", completed.status());
        assertTrue(completed.clinicianDisclaimer().contains("Non-diagnostic"));
    }

    @Test
    void providerAndDoctorDuty_enforces_telemedicine_and_cases() throws Exception {
        UUID userId = UUID.randomUUID();
        UUID doctorId = UUID.randomUUID();
        UUID providerId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();

        MedicalProvider radiology = new MedicalProvider("Rapid CT", "RADIOLOGY", "Imaging", "Maadi", 29.9, 31.2, "123", true, false);
        setId(radiology, providerId);
        when(medicalProviders.findById(providerId)).thenReturn(Optional.of(radiology));

        ApiException ex = assertThrows(ApiException.class, () -> medicalProviderService.bookProviderAppointment(
                userId, new HealthcareDtos.CreateProviderAppointmentRequest(providerId, Instant.now(), "TELEMEDICINE", "Checkup")));
        assertEquals(HttpStatus.BAD_REQUEST, ex.status());
        assertEquals("TELEMEDICINE_UNAVAILABLE", ex.code());

        MedicalProvider doctorProvider = new MedicalProvider("Dr. Amina", "DOCTOR", "Cardiology", "Cairo", 30.0, 31.2, "123", true, true);
        setId(doctorProvider, providerId);
        doctorProvider.setOwnerUserId(doctorId);
        when(medicalProviders.findFirstByOwnerUserId(doctorId)).thenReturn(Optional.of(doctorProvider));
        when(medicalProviders.save(any(MedicalProvider.class))).thenAnswer(i -> i.getArgument(0));

        HealthcareDtos.MedicalProviderResponse dutyResp = medicalProviderService.updateMyDuty(
                doctorId, new HealthcareDtos.DoctorDutyRequest(false, true));
        assertFalse(dutyResp.onDuty());
        assertTrue(dutyResp.telemedicineEnabled());

        Incident inc = new Incident(userId, new EmergencyType("CARDIAC", "Cardiac"), 30.0, 31.2, "Chest pain", "CRITICAL");
        inc.setId(incidentId);
        inc.setAssignedDoctorId(doctorId);
        when(incidents.findByAssignedDoctorIdOrderByCreatedAtDesc(doctorId)).thenReturn(List.of(inc));
        when(medicalHandovers.findByIncidentIdInOrderByCreatedAtDesc(List.of(incidentId))).thenReturn(List.of());

        HealthcareDtos.DoctorCasesResponse cases = medicalProviderService.getMyCases(doctorId);
        assertEquals(1, cases.cases().size());
        assertEquals(incidentId, cases.cases().get(0).incidentId());
    }

    @Test
    void deliveryTrackAndStatus_enforces_ownership_and_state_machine() throws Exception {
        UUID ownerId = UUID.randomUUID();
        UUID bystanderId = UUID.randomUUID();
        UUID pharmacistId = UUID.randomUUID();
        UUID pharmacyId = UUID.randomUUID();
        UUID orderId = UUID.randomUUID();

        MedicineOrder order = new MedicineOrder(ownerId, pharmacyId, UUID.randomUUID(), 1, true, "Zamalek");
        setId(order, orderId);
        MedicalDelivery delivery = new MedicalDelivery(orderId, "SA-DEL-12345678", "Courier", "123", 20, "A", "B");

        when(medicalDeliveries.findByTrackingCodeIgnoreCase("SA-DEL-12345678")).thenReturn(Optional.of(delivery));
        when(medicineOrders.findById(orderId)).thenReturn(Optional.of(order));
        when(pharmacies.existsByIdAndOwnerUserId(pharmacyId, pharmacistId)).thenReturn(true);
        when(medicalDeliveries.save(any(MedicalDelivery.class))).thenAnswer(i -> i.getArgument(0));

        // Bystander cannot track
        assertThrows(ApiException.class, () -> medicalDeliveryService.trackDelivery(auth(bystanderId, "USER"), "SA-DEL-12345678"));

        // Owner can track
        HealthcareDtos.MedicalDeliveryResponse tracked = medicalDeliveryService.trackDelivery(auth(ownerId, "USER"), "SA-DEL-12345678");
        assertEquals("SA-DEL-12345678", tracked.trackingCode());

        // Pharmacist updates to DELIVERED
        HealthcareDtos.MedicalDeliveryResponse updated = medicalDeliveryService.updateDeliveryStatus(
                auth(pharmacistId, "PHARMACIST"), "SA-DEL-12345678", "DELIVERED", null);
        assertEquals("DELIVERED", updated.deliveryStatus());
        assertEquals(0, updated.etaMinutes());
        assertNotNull(updated.deliveredAt());
        verify(healthcareNotifications).notifyMedicineOrderUpdated(eq(order), eq(pharmacistId), eq("DELIVERY_DELIVERED"));

        // Cannot transition out of terminal DELIVERED
        assertThrows(ApiException.class, () -> medicalDeliveryService.updateDeliveryStatus(
                auth(pharmacistId, "PHARMACIST"), "SA-DEL-12345678", "IN_TRANSIT", null));
    }

    @Test
    void createAndAcknowledgeHandover_enforces_hospital_ownership_and_emits_notifications_13_and_14() throws Exception {
        UUID emsId = UUID.randomUUID();
        UUID hospitalStaffId = UUID.randomUUID();
        UUID hospitalId = UUID.randomUUID();
        UUID incidentId = UUID.randomUUID();
        UUID handoverId = UUID.randomUUID();

        Incident inc = new Incident(UUID.randomUUID(), new EmergencyType("CARDIAC", "Cardiac"), 30.0, 31.2, "Urgent", "CRITICAL");
        inc.setId(incidentId);
        Hospital hospital = new Hospital("Nile Cardiac", 30.05, 31.24, true, 20);
        hospital.setId(hospitalId);

        when(incidents.findById(incidentId)).thenReturn(Optional.of(inc));
        when(hospitals.existsById(hospitalId)).thenReturn(true);
        when(hospitals.findAllById(any())).thenReturn(List.of(hospital));
        when(medicalHandovers.save(any(MedicalHandover.class))).thenAnswer(i -> {
            MedicalHandover ho = i.getArgument(0);
            setId(ho, handoverId);
            return ho;
        });

        HealthcareDtos.MedicalHandoverResponse created = medicalHandoverService.createHandover(
                emsId, new HealthcareDtos.CreateHandoverRequest(
                        incidentId, hospitalId, "CRITICAL Cardiac", "BP 100/60", "O2 4L", "Penicillin", "Aspirin"));
        assertEquals("TRANSFERRED", created.handoverStatus());
        verify(emergencyNotifications).notifyHandoverCreated(any(MedicalHandover.class), eq(inc));

        MedicalHandover stored = new MedicalHandover(
                incidentId, emsId, hospitalId, "CRITICAL Cardiac", "BP 100/60", "O2 4L", "Penicillin", "Aspirin");
        setId(stored, handoverId);
        when(medicalHandovers.findById(handoverId)).thenReturn(Optional.of(stored));
        when(hospitalPartnerRequests.findByUserId(hospitalStaffId)).thenReturn(Optional.of(
                approvedPartnerRequest(hospitalStaffId, hospitalId)));

        HealthcareDtos.MedicalHandoverResponse acked = medicalHandoverService.acknowledgeHandover(
                auth(hospitalStaffId, "HOSPITAL"), handoverId, "Dr. Tariq ER Lead");
        assertEquals("ACKNOWLEDGED", acked.handoverStatus());
        assertEquals("Dr. Tariq ER Lead", acked.receivingStaffName());
        assertNotNull(acked.acknowledgedAt());
        verify(audit).record(eq(hospitalStaffId), eq("MEDICAL_HANDOVER_ACKNOWLEDGED"), eq("MEDICAL_HANDOVER"), any());
        verify(emergencyNotifications).notifyHandoverAcknowledged(any(MedicalHandover.class), eq(hospitalStaffId));
    }

    private com.smartaid.platform.auth.HospitalPartnerRequest approvedPartnerRequest(UUID userId, UUID hospitalId) {
        var req = new com.smartaid.platform.auth.HospitalPartnerRequest(userId, "Nile Cardiac", "REG-1");
        req.setStatus("APPROVED");
        req.setHospitalId(hospitalId);
        return req;
    }
}
