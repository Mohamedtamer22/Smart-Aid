package com.smartaid.platform.integration;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.Role;
import com.smartaid.platform.auth.RoleRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.healthcare.BloodBank;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.BloodInventory;
import com.smartaid.platform.healthcare.BloodInventoryRepository;
import com.smartaid.platform.healthcare.LabServiceEntity;
import com.smartaid.platform.healthcare.LabServiceRepository;
import com.smartaid.platform.healthcare.Laboratory;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.Medicine;
import com.smartaid.platform.healthcare.MedicineDonation;
import com.smartaid.platform.healthcare.MedicineDonationRepository;
import com.smartaid.platform.healthcare.MedicineRepository;
import com.smartaid.platform.healthcare.Pharmacy;
import com.smartaid.platform.healthcare.PharmacyInventory;
import com.smartaid.platform.healthcare.PharmacyInventoryRepository;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.security.JwtService;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.core.io.ByteArrayResource;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;

@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
    properties = {
        "smartaid.demo.seed=false",
        "smartaid.scheduling.enabled=false"
    }
)
class HealthcareWorkflowsPostgresIntegrationTest {

    private static final String TEST_DATABASE_URL = System.getenv().getOrDefault(
            "SMARTAID_TEST_DB_URL", "jdbc:postgresql://127.0.0.1:5432/smartaid_test");

    static {
        if (!TEST_DATABASE_URL.matches("(?i).*?/smartaid_test(?:[?].*)?$")) {
            throw new IllegalStateException(
                    "Healthcare integration tests may run only against a database named smartaid_test");
        }
    }

    @TempDir
    static Path tempLabResultsDir;

    @DynamicPropertySource
    static void overrideStorageDir(DynamicPropertyRegistry registry) {
        registry.add("smartaid.storage.lab-results-dir", () -> tempLabResultsDir.toAbsolutePath().toString());
        registry.add("spring.datasource.url", () -> TEST_DATABASE_URL);
        registry.add("smartaid.security.jwt-secret", () -> "smartaid-integration-test-secret-at-least-32-bytes");
    }

    @Autowired private TestRestTemplate rest;
    @Autowired private JwtService jwtService;
    @Autowired private PasswordEncoder passwordEncoder;
    @Autowired private RoleRepository roles;
    @Autowired private UserAccountRepository users;
    @Autowired private BloodBankRepository bloodBanks;
    @Autowired private BloodInventoryRepository bloodInventories;
    @Autowired private PharmacyRepository pharmacies;
    @Autowired private MedicineRepository medicines;
    @Autowired private PharmacyInventoryRepository pharmacyInventories;
    @Autowired private MedicineDonationRepository medicineDonations;
    @Autowired private LaboratoryRepository laboratories;
    @Autowired private LabServiceRepository labServices;
    @Autowired private HospitalPartnerRequestRepository hospitalPartnerRequests;
    @Autowired private JdbcTemplate jdbc;
    @Autowired private ObjectMapper objectMapper;

    private UserAccount createTestUser(String tag, String... roleCodes) {
        Set<Role> assigned = new HashSet<>();
        for (String code : roleCodes) {
            Role role = roles.findByCode(code)
                    .orElseThrow(() -> new IllegalStateException("Missing role: " + code));
            assigned.add(role);
        }
        Role primary = assigned.iterator().next();
        String suffix = UUID.randomUUID().toString().substring(0, 8);
        UserAccount account = new UserAccount(
                "it." + tag + "." + suffix + "@smartaid.local",
                passwordEncoder.encode("SmartAidIT2026!"),
                "IT " + tag + " " + suffix,
                primary
        );
        account.setRoles(assigned);
        return users.saveAndFlush(account);
    }

    private String tokenFor(UserAccount user, String... roleCodes) {
        return jwtService.createAccessToken(user.getId(), user.getEmail(), Arrays.asList(roleCodes));
    }

    private HttpHeaders bearerJsonHeaders(String token) {
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        headers.setContentType(MediaType.APPLICATION_JSON);
        return headers;
    }

    private void cleanupEntities(
            List<UUID> bloodRequestIds,
            List<UUID> bloodOfferIds,
            List<UUID> bloodBankIds,
            List<UUID> assistReqIds,
            List<UUID> donationIds,
            List<UUID> medicineOrderIds,
            List<UUID> pharmacyIds,
            List<UUID> medicineIds,
            List<UUID> labAppIds,
            List<UUID> labServiceIds,
            List<UUID> labIds,
            List<UUID> partnerReqIds,
            List<UUID> createdHospitalIds,
            List<UUID> userIds
    ) {
        for (UUID id : bloodOfferIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM blood_donation_offers WHERE id = ?", id);
        }
        for (UUID id : bloodRequestIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM blood_requests WHERE id = ?", id);
        }
        for (UUID id : bloodBankIds) {
            jdbc.update("DELETE FROM blood_inventory WHERE blood_bank_id = ?", id);
            jdbc.update("DELETE FROM blood_banks WHERE id = ?", id);
        }
        for (UUID id : assistReqIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM medicine_assistance_requests WHERE id = ?", id);
        }
        for (UUID id : donationIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM medicine_donations WHERE id = ?", id);
        }
        for (UUID id : medicineOrderIds) {
            jdbc.update("DELETE FROM medical_deliveries WHERE order_id = ?", id);
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM medicine_orders WHERE id = ?", id);
        }
        for (UUID id : pharmacyIds) {
            jdbc.update("DELETE FROM pharmacy_inventory WHERE pharmacy_id = ?", id);
            jdbc.update("DELETE FROM pharmacies WHERE id = ?", id);
        }
        for (UUID id : medicineIds) {
            jdbc.update("DELETE FROM medicines WHERE id = ?", id);
        }
        for (UUID id : labAppIds) {
            jdbc.update("DELETE FROM notifications WHERE entity_id = ?", id);
            jdbc.update("DELETE FROM notification_events WHERE aggregate_id = ?", id);
            jdbc.update("DELETE FROM lab_appointments WHERE id = ?", id);
        }
        for (UUID id : labServiceIds) {
            jdbc.update("DELETE FROM lab_services WHERE id = ?", id);
        }
        for (UUID id : labIds) {
            jdbc.update("DELETE FROM laboratories WHERE id = ?", id);
        }
        for (UUID id : partnerReqIds) {
            jdbc.update("DELETE FROM hospital_partner_requests WHERE id = ?", id);
        }
        for (UUID id : createdHospitalIds) {
            jdbc.update("DELETE FROM hospital_specialties WHERE hospital_id = ?", id);
            jdbc.update("DELETE FROM hospital_resources WHERE hospital_id = ?", id);
            jdbc.update("DELETE FROM hospitals WHERE id = ?", id);
        }
        for (UUID uid : userIds) {
            jdbc.update("DELETE FROM blood_donor_profiles WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM notification_deliveries WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM notifications WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM notification_events WHERE actor_id = ?", uid);
            jdbc.update("DELETE FROM audit_logs WHERE actor_id = ?", uid);
            jdbc.update("DELETE FROM refresh_tokens WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM user_roles WHERE user_id = ?", uid);
            jdbc.update("DELETE FROM users WHERE id = ?", uid);
        }
    }

    @Test
    void bloodBankWorkflow_resolvesNullBank_preventsDoubleDeduction_creditsOffers_andIsolatesCrossBank() throws Exception {
        List<UUID> userIds = new ArrayList<>();
        List<UUID> bankIds = new ArrayList<>();
        List<UUID> reqIds = new ArrayList<>();
        List<UUID> offerIds = new ArrayList<>();

        try {
            UserAccount staffA = createTestUser("bb_a", "USER", "BLOOD_BANK_STAFF");
            UserAccount staffB = createTestUser("bb_b", "USER", "BLOOD_BANK_STAFF");
            UserAccount citizen = createTestUser("bb_cit", "USER");
            UserAccount donor = createTestUser("bb_don", "USER");
            userIds.addAll(List.of(staffA.getId(), staffB.getId(), citizen.getId(), donor.getId()));

            BloodBank bankA = new BloodBank("IT Blood Bank A " + UUID.randomUUID().toString().substring(0, 6), "Cairo", 30.04, 31.23, "+20100001", true);
            bankA.setOwnerUserId(staffA.getId());
            bankA = bloodBanks.saveAndFlush(bankA);

            BloodBank bankB = new BloodBank("IT Blood Bank B " + UUID.randomUUID().toString().substring(0, 6), "Giza", 30.01, 31.21, "+20100002", true);
            bankB.setOwnerUserId(staffB.getId());
            bankB = bloodBanks.saveAndFlush(bankB);
            bankIds.addAll(List.of(bankA.getId(), bankB.getId()));

            bloodInventories.saveAndFlush(new BloodInventory(bankA.getId(), "O-", 3));
            bloodInventories.saveAndFlush(new BloodInventory(bankB.getId(), "O-", 5));

            String tokStaffA = tokenFor(staffA, "USER", "BLOOD_BANK_STAFF");
            String tokStaffB = tokenFor(staffB, "USER", "BLOOD_BANK_STAFF");
            String tokCitizen = tokenFor(citizen, "USER");
            String tokDonor = tokenFor(donor, "USER");

            // 1. Donor registers profile with mandatory eligibility disclaimer
            ResponseEntity<String> donorResp = rest.exchange(
                    "/api/blood-donors/me",
                    HttpMethod.PUT,
                    new HttpEntity<>(Map.of(
                            "reportedBloodGroup", "O-",
                            "available", true,
                            "latitude", 30.045,
                            "longitude", 31.235,
                            "eligibilityDisclaimerAccepted", true,
                            "notes", "IT eligible donor"
                    ), bearerJsonHeaders(tokDonor)),
                    String.class
            );
            assertEquals(HttpStatus.OK, donorResp.getStatusCode());
            assertTrue(objectMapper.readTree(donorResp.getBody()).get("preliminaryDisclaimer").asText().contains("Preliminary"));

            // 2. Citizen creates blood request with bloodBankId = null
            ResponseEntity<String> reqResp = rest.exchange(
                    "/api/blood-requests",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("bloodGroup", "O-", "unitsRequested", 2, "urgency", "URGENT"), bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, reqResp.getStatusCode());
            UUID reqId = UUID.fromString(objectMapper.readTree(reqResp.getBody()).get("id").asText());
            reqIds.add(reqId);

            // 3. staffA allocates without specifying bloodBankId -> resolves staffA's bankA, sets inventoryDeducted=true, decrements 3 -> 1
            ResponseEntity<String> allocResp = rest.exchange(
                    "/api/blood-requests/" + reqId + "/status",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "ALLOCATED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, allocResp.getStatusCode());
            JsonNode allocJson = objectMapper.readTree(allocResp.getBody());
            assertEquals(bankA.getId().toString(), allocJson.get("bloodBankId").asText());
            assertTrue(allocJson.get("inventoryDeducted").asBoolean());
            assertEquals(1, bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCase(bankA.getId(), "O-").orElseThrow().getUnitsAvailable());

            // 4. Transitioning ALLOCATED -> FULFILLED does NOT double-deduct stock
            ResponseEntity<String> fulfillResp = rest.exchange(
                    "/api/blood-requests/" + reqId + "/status",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "FULFILLED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, fulfillResp.getStatusCode());
            assertEquals(1, bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCase(bankA.getId(), "O-").orElseThrow().getUnitsAvailable());

            // 5. Cross-bank isolation: staffB cannot read matching donors or update inventory for bankA
            ResponseEntity<String> crossMatch = rest.exchange(
                    "/api/blood-requests/" + reqId + "/matching-donors",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokStaffB)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, crossMatch.getStatusCode());
            assertEquals("ACCESS_DENIED", objectMapper.readTree(crossMatch.getBody()).get("code").asText());

            ResponseEntity<String> crossInv = rest.exchange(
                    "/api/blood-banks/" + bankA.getId() + "/inventory/O-",
                    HttpMethod.PUT,
                    new HttpEntity<>(Map.of("unitsAvailable", 99), bearerJsonHeaders(tokStaffB)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, crossInv.getStatusCode());

            // 6. Insufficient stock guard: requesting 3 units from bankA (1 left) -> 409 INSUFFICIENT_STOCK
            ResponseEntity<String> req2Resp = rest.exchange(
                    "/api/blood-requests",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("bloodBankId", bankA.getId(), "bloodGroup", "O-", "unitsRequested", 3, "urgency", "STAT"),
                            bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, req2Resp.getStatusCode());
            UUID req2Id = UUID.fromString(objectMapper.readTree(req2Resp.getBody()).get("id").asText());
            reqIds.add(req2Id);

            ResponseEntity<String> insResp = rest.exchange(
                    "/api/blood-requests/" + req2Id + "/status",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "ALLOCATED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.CONFLICT, insResp.getStatusCode());
            assertEquals("INSUFFICIENT_STOCK", objectMapper.readTree(insResp.getBody()).get("code").asText());

            // 7. Matching donors returns anonymized summary + disclaimer
            ResponseEntity<String> matchResp = rest.exchange(
                    "/api/blood-requests/" + req2Id + "/matching-donors",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, matchResp.getStatusCode());
            JsonNode matchJson = objectMapper.readTree(matchResp.getBody());
            assertTrue(matchJson.get("totalEligibleDonors").asInt() >= 1);
            assertTrue(matchJson.get("preliminaryMatchDisclaimer").asText().contains("crossmatch"));

            // 8. Donor offer completed with creditInventory=true increments bankA O- stock (1 -> 2)
            ResponseEntity<String> offerResp = rest.exchange(
                    "/api/blood-donation-offers",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("bloodBankId", bankA.getId(), "reportedBloodGroup", "O-", "unitsOffered", 1),
                            bearerJsonHeaders(tokDonor)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, offerResp.getStatusCode());
            UUID offerId = UUID.fromString(objectMapper.readTree(offerResp.getBody()).get("id").asText());
            offerIds.add(offerId);

            ResponseEntity<String> completeOffer = rest.exchange(
                    "/api/blood-donation-offers/" + offerId + "/status",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "COMPLETED", "creditInventory", true), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, completeOffer.getStatusCode());
            assertEquals(2, bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCase(bankA.getId(), "O-").orElseThrow().getUnitsAvailable());
        } finally {
            cleanupEntities(reqIds, offerIds, bankIds, List.of(), List.of(), List.of(),
                    List.of(), List.of(), List.of(), List.of(), List.of(), List.of(), List.of(), userIds);
        }
    }

    @Test
    void pharmacyRxVerification_andLockedMedicineAssistanceExpiryGuard_workEndToEnd() throws Exception {
        List<UUID> userIds = new ArrayList<>();
        List<UUID> pharmacyIds = new ArrayList<>();
        List<UUID> medicineIds = new ArrayList<>();
        List<UUID> orderIds = new ArrayList<>();
        List<UUID> donationIds = new ArrayList<>();
        List<UUID> assistIds = new ArrayList<>();

        try {
            UserAccount staffA = createTestUser("ph_a", "USER", "PHARMACIST");
            UserAccount staffB = createTestUser("ph_b", "USER", "PHARMACIST");
            UserAccount citizen = createTestUser("ph_cit", "USER");
            userIds.addAll(List.of(staffA.getId(), staffB.getId(), citizen.getId()));

            Pharmacy pharmA = new Pharmacy("IT Pharmacy A " + UUID.randomUUID().toString().substring(0, 6), "Cairo", 30.04, 31.23, "+20100010", "24/7", true, true);
            pharmA.setOwnerUserId(staffA.getId());
            pharmA = pharmacies.saveAndFlush(pharmA);

            Pharmacy pharmB = new Pharmacy("IT Pharmacy B " + UUID.randomUUID().toString().substring(0, 6), "Giza", 30.01, 31.21, "+20100011", "24/7", true, true);
            pharmB.setOwnerUserId(staffB.getId());
            pharmB = pharmacies.saveAndFlush(pharmB);
            pharmacyIds.addAll(List.of(pharmA.getId(), pharmB.getId()));

            Medicine rxMed = medicines.saveAndFlush(new Medicine("IT Amoxicillin " + UUID.randomUUID().toString().substring(0, 6), "Amoxicillin", "Capsule", false, true));
            medicineIds.add(rxMed.getId());
            pharmacyInventories.saveAndFlush(new PharmacyInventory(pharmA.getId(), rxMed.getId(), 5, BigDecimal.valueOf(85.00)));

            String tokStaffA = tokenFor(staffA, "USER", "PHARMACIST");
            String tokStaffB = tokenFor(staffB, "USER", "PHARMACIST");
            String tokCitizen = tokenFor(citizen, "USER");

            // 1. Rx medicine without prescriptionReference -> 403 PRESCRIPTION_REQUIRED
            ResponseEntity<String> missingRx = rest.exchange(
                    "/api/pharmacies/orders",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("pharmacyId", pharmA.getId(), "medicineId", rxMed.getId(), "quantity", 1, "deliveryRequested", false),
                            bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, missingRx.getStatusCode());
            assertEquals("PRESCRIPTION_REQUIRED", objectMapper.readTree(missingRx.getBody()).get("code").asText());

            // 2. Rx medicine WITH prescriptionReference -> 201 RX_PENDING (stock untouched at 5)
            ResponseEntity<String> rxPlaced = rest.exchange(
                    "/api/pharmacies/orders",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "pharmacyId", pharmA.getId(),
                            "medicineId", rxMed.getId(),
                            "quantity", 1,
                            "deliveryRequested", false,
                            "prescriptionReference", "RX-IT-2026-01"
                    ), bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, rxPlaced.getStatusCode());
            JsonNode rxOrderJson = objectMapper.readTree(rxPlaced.getBody());
            UUID rxOrderId = UUID.fromString(rxOrderJson.get("id").asText());
            orderIds.add(rxOrderId);
            assertEquals("RX_PENDING", rxOrderJson.get("orderStatus").asText());
            assertFalse(rxOrderJson.get("prescriptionVerified").asBoolean());
            assertEquals(5, pharmacyInventories.findByPharmacyIdAndMedicineId(pharmA.getId(), rxMed.getId()).orElseThrow().getStockQuantity());

            // 3. staffB cannot verify Rx order belonging to pharmA -> 403 ACCESS_DENIED
            ResponseEntity<String> crossVerify = rest.exchange(
                    "/api/pharmacies/orders/" + rxOrderId + "/verify-prescription",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("approved", true), bearerJsonHeaders(tokStaffB)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, crossVerify.getStatusCode());

            // 4. staffA cannot bypass /verify-prescription using PATCH /status -> 409 INVALID_STATUS_TRANSITION
            ResponseEntity<String> bypassRes = rest.exchange(
                    "/api/pharmacies/orders/" + rxOrderId + "/status",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "DISPENSED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.CONFLICT, bypassRes.getStatusCode());

            // 5. staffA approves Rx -> APPROVED and stock decrements 5 -> 4
            ResponseEntity<String> verifyOk = rest.exchange(
                    "/api/pharmacies/orders/" + rxOrderId + "/verify-prescription",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("approved", true), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, verifyOk.getStatusCode());
            JsonNode approvedJson = objectMapper.readTree(verifyOk.getBody());
            assertEquals("APPROVED", approvedJson.get("orderStatus").asText());
            assertTrue(approvedJson.get("prescriptionVerified").asBoolean());
            assertEquals(4, pharmacyInventories.findByPharmacyIdAndMedicineId(pharmA.getId(), rxMed.getId()).orElseThrow().getStockQuantity());

            // 6. Safe Medicine Donation + PESSIMISTIC_WRITE Allocation + EXPIRED_BLOCKED persistence
            ResponseEntity<String> donRes = rest.exchange(
                    "/api/medicine-donations",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "pharmacyId", pharmA.getId(),
                            "medicineId", rxMed.getId(),
                            "medicineName", rxMed.getName(),
                            "quantity", 2,
                            "expiryDate", LocalDate.now().plusMonths(6).toString(),
                            "sealedPackagingConfirmed", true,
                            "isPrescriptionMedicine", true
                    ), bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, donRes.getStatusCode());
            UUID donationId = UUID.fromString(objectMapper.readTree(donRes.getBody()).get("id").asText());
            donationIds.add(donationId);

            ResponseEntity<String> revRes = rest.exchange(
                    "/api/medicine-donations/" + donationId + "/review",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("status", "APPROVED_STOCKED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, revRes.getStatusCode());

            // Assistance request without Rx blocked on allocation (403 PRESCRIPTION_REQUIRED)
            ResponseEntity<String> assistNoRxRes = rest.exchange(
                    "/api/medicine-assistance-requests",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "pharmacyId", pharmA.getId(),
                            "medicineId", rxMed.getId(),
                            "requestedMedicineName", rxMed.getName(),
                            "quantityRequested", 1
                    ), bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, assistNoRxRes.getStatusCode());
            UUID assistNoRxId = UUID.fromString(objectMapper.readTree(assistNoRxRes.getBody()).get("id").asText());
            assistIds.add(assistNoRxId);

            ResponseEntity<String> allocNoRx = rest.exchange(
                    "/api/medicine-assistance-requests/" + assistNoRxId + "/allocate",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("donationId", donationId, "status", "ALLOCATED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, allocNoRx.getStatusCode());
            assertEquals("PRESCRIPTION_REQUIRED", objectMapper.readTree(allocNoRx.getBody()).get("code").asText());

            // Assistance request WITH Rx allocates 1 unit cleanly
            ResponseEntity<String> assistWithRxRes = rest.exchange(
                    "/api/medicine-assistance-requests",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "pharmacyId", pharmA.getId(),
                            "medicineId", rxMed.getId(),
                            "requestedMedicineName", rxMed.getName(),
                            "quantityRequested", 1,
                            "prescriptionReference", "RX-ASSIST-01"
                    ), bearerJsonHeaders(tokCitizen)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, assistWithRxRes.getStatusCode());
            UUID assistWithRxId = UUID.fromString(objectMapper.readTree(assistWithRxRes.getBody()).get("id").asText());
            assistIds.add(assistWithRxId);

            ResponseEntity<String> allocOk = rest.exchange(
                    "/api/medicine-assistance-requests/" + assistWithRxId + "/allocate",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("donationId", donationId, "status", "ALLOCATED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, allocOk.getStatusCode());
            assertEquals("ALLOCATED", objectMapper.readTree(allocOk.getBody()).get("status").asText());
            MedicineDonation updatedLot = medicineDonations.findById(donationId).orElseThrow();
            assertEquals(1, updatedLot.getAllocatedQuantity());
            assertEquals(1, updatedLot.getRemainingQuantity());

            // Simulate lot expiry in DB -> allocation fails 409 DONATION_EXPIRED and persists EXPIRED_BLOCKED via REQUIRES_NEW
            jdbc.update("UPDATE medicine_donations SET expiry_date = ? WHERE id = ?", LocalDate.now().minusDays(1), donationId);
            ResponseEntity<String> expiredAlloc = rest.exchange(
                    "/api/medicine-assistance-requests/" + assistNoRxId + "/allocate",
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("donationId", donationId, "status", "ALLOCATED"), bearerJsonHeaders(tokStaffA)),
                    String.class
            );
            assertEquals(HttpStatus.CONFLICT, expiredAlloc.getStatusCode());
            assertEquals("DONATION_EXPIRED", objectMapper.readTree(expiredAlloc.getBody()).get("code").asText());
            assertEquals("EXPIRED_BLOCKED", medicineDonations.findById(donationId).orElseThrow().getStatus());
        } finally {
            cleanupEntities(List.of(), List.of(), List.of(), assistIds, donationIds, orderIds,
                    pharmacyIds, medicineIds, List.of(), List.of(), List.of(), List.of(), List.of(), userIds);
        }
    }

    @Test
    void labResultFileStorageAndRbac_andAdminOrganizationVerificationQueue_workEndToEnd() throws Exception {
        List<UUID> userIds = new ArrayList<>();
        List<UUID> labIds = new ArrayList<>();
        List<UUID> labServiceIds = new ArrayList<>();
        List<UUID> labAppIds = new ArrayList<>();
        List<UUID> pharmacyIds = new ArrayList<>();
        List<UUID> partnerReqIds = new ArrayList<>();
        List<UUID> createdHospitalIds = new ArrayList<>();

        try {
            UserAccount labStaffA = createTestUser("lab_a", "USER", "LAB_STAFF");
            UserAccount labStaffB = createTestUser("lab_b", "USER", "LAB_STAFF");
            UserAccount patient = createTestUser("lab_pat", "USER");
            UserAccount bystander = createTestUser("lab_bys", "USER");
            UserAccount admin = createTestUser("adm_q", "USER", "ADMIN");
            UserAccount hospApplicant = createTestUser("hosp_app", "USER", "HOSPITAL");
            userIds.addAll(List.of(labStaffA.getId(), labStaffB.getId(), patient.getId(), bystander.getId(), admin.getId(), hospApplicant.getId()));

            Laboratory labA = new Laboratory("IT Lab A " + UUID.randomUUID().toString().substring(0, 6), "Cairo", 30.04, 31.23, "+20100020", true);
            labA.setOwnerUserId(labStaffA.getId());
            labA = laboratories.saveAndFlush(labA);

            Laboratory labB = new Laboratory("IT Lab B " + UUID.randomUUID().toString().substring(0, 6), "Giza", 30.01, 31.21, "+20100021", true);
            labB.setOwnerUserId(labStaffB.getId());
            labB = laboratories.saveAndFlush(labB);
            labIds.addAll(List.of(labA.getId(), labB.getId()));

            LabServiceEntity svc = labServices.saveAndFlush(new LabServiceEntity(labA.getId(), "Troponin-I IT", "CARDIAC", 2, BigDecimal.valueOf(350)));
            labServiceIds.add(svc.getId());

            String tokLabA = tokenFor(labStaffA, "USER", "LAB_STAFF");
            String tokLabB = tokenFor(labStaffB, "USER", "LAB_STAFF");
            String tokPatient = tokenFor(patient, "USER");
            String tokBystander = tokenFor(bystander, "USER");
            String tokAdmin = tokenFor(admin, "USER", "ADMIN");
            String tokHospApplicant = tokenFor(hospApplicant, "USER", "HOSPITAL");

            // 1. labStaffA enables home collection on service; labStaffB blocked (403)
            ResponseEntity<String> patchSvcB = rest.exchange(
                    "/api/laboratories/" + labA.getId() + "/services/" + svc.getId(),
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("homeCollectionSupported", true), bearerJsonHeaders(tokLabB)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, patchSvcB.getStatusCode());

            ResponseEntity<String> patchSvcA = rest.exchange(
                    "/api/laboratories/" + labA.getId() + "/services/" + svc.getId(),
                    HttpMethod.PATCH,
                    new HttpEntity<>(Map.of("homeCollectionSupported", true, "preparationInstructions", "No special prep"),
                            bearerJsonHeaders(tokLabA)),
                    String.class
            );
            assertEquals(HttpStatus.OK, patchSvcA.getStatusCode());
            assertTrue(objectMapper.readTree(patchSvcA.getBody()).get("homeCollectionSupported").asBoolean());

            // 2. Booking homeCollection=true without collectionAddress -> 400 COLLECTION_ADDRESS_REQUIRED
            ResponseEntity<String> badBook = rest.exchange(
                    "/api/lab-appointments",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "laboratoryId", labA.getId(),
                            "labServiceId", svc.getId(),
                            "scheduledAt", Instant.now().plusSeconds(3600).toString(),
                            "homeCollection", true,
                            "collectionAddress", " "
                    ), bearerJsonHeaders(tokPatient)),
                    String.class
            );
            assertEquals(HttpStatus.BAD_REQUEST, badBook.getStatusCode());
            assertEquals("COLLECTION_ADDRESS_REQUIRED", objectMapper.readTree(badBook.getBody()).get("code").asText());

            // 3. Valid home collection booking -> 201
            ResponseEntity<String> okBook = rest.exchange(
                    "/api/lab-appointments",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of(
                            "laboratoryId", labA.getId(),
                            "labServiceId", svc.getId(),
                            "scheduledAt", Instant.now().plusSeconds(3600).toString(),
                            "homeCollection", true,
                            "collectionAddress", "14 Tahrir Sq, Cairo"
                    ), bearerJsonHeaders(tokPatient)),
                    String.class
            );
            assertEquals(HttpStatus.CREATED, okBook.getStatusCode());
            UUID appId = UUID.fromString(objectMapper.readTree(okBook.getBody()).get("id").asText());
            labAppIds.add(appId);

            // 4. Spoofed PDF bytes rejected (400 INVALID_FILE_SIGNATURE) & cross-lab upload rejected (403 ACCESS_DENIED)
            byte[] spoofBytes = "NOTAPDF".getBytes(StandardCharsets.UTF_8);
            ResponseEntity<String> spoofUpload = uploadPdf(appId, tokLabA, "evil.pdf", spoofBytes);
            assertEquals(HttpStatus.BAD_REQUEST, spoofUpload.getStatusCode());
            assertEquals("INVALID_FILE_SIGNATURE", objectMapper.readTree(spoofUpload.getBody()).get("code").asText());

            byte[] validPdf = "%PDF-1.4\n1 0 obj\n<<>>\nendobj\n".getBytes(StandardCharsets.US_ASCII);
            ResponseEntity<String> crossUpload = uploadPdf(appId, tokLabB, "report.pdf", validPdf);
            assertEquals(HttpStatus.FORBIDDEN, crossUpload.getStatusCode());

            // 5. Owning labStaffA uploads valid PDF -> 200; bystander gets 403; patient downloads with attachment + nosniff
            ResponseEntity<String> okUpload = uploadPdf(appId, tokLabA, "../../report.pdf", validPdf);
            assertEquals(HttpStatus.OK, okUpload.getStatusCode());
            assertEquals("/api/lab-appointments/" + appId + "/result-file",
                    objectMapper.readTree(okUpload.getBody()).get("resultFileUrl").asText());

            ResponseEntity<byte[]> unauthDl = rest.exchange(
                    "/api/lab-appointments/" + appId + "/result-file",
                    HttpMethod.GET,
                    HttpEntity.EMPTY,
                    byte[].class
            );
            assertEquals(HttpStatus.UNAUTHORIZED, unauthDl.getStatusCode());

            ResponseEntity<String> bystanderDl = rest.exchange(
                    "/api/lab-appointments/" + appId + "/result-file",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokBystander)),
                    String.class
            );
            assertEquals(HttpStatus.FORBIDDEN, bystanderDl.getStatusCode());

            ResponseEntity<byte[]> patientDl = rest.exchange(
                    "/api/lab-appointments/" + appId + "/result-file",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokPatient)),
                    byte[].class
            );
            assertEquals(HttpStatus.OK, patientDl.getStatusCode());
            assertEquals("nosniff", patientDl.getHeaders().getFirst("X-Content-Type-Options"));
            assertTrue(String.valueOf(patientDl.getHeaders().getFirst(HttpHeaders.CONTENT_DISPOSITION)).contains("attachment"));
            assertNotNull(patientDl.getBody());
            assertTrue(new String(patientDl.getBody(), StandardCharsets.US_ASCII).startsWith("%PDF-1.4"));

            // 6. Admin Organization Verification Queue: pending hospital partner + pending pharmacy -> approve both
            String pendingHospName = "IT Partner Hospital " + UUID.randomUUID().toString().substring(0, 6);
            HospitalPartnerRequest partnerReq = new HospitalPartnerRequest(hospApplicant.getId(), pendingHospName, "IT-PART-01");
            partnerReq.setLatitude(30.055);
            partnerReq.setLongitude(31.245);
            partnerReq = hospitalPartnerRequests.saveAndFlush(partnerReq);
            partnerReqIds.add(partnerReq.getId());

            Pharmacy pendingPharm = new Pharmacy("IT Pending Pharm " + UUID.randomUUID().toString().substring(0, 6),
                    "Maadi", 29.96, 31.25, "+20100099", "24/7", false, true);
            pendingPharm.setVerificationStatus("PENDING");
            pendingPharm = pharmacies.saveAndFlush(pendingPharm);
            pharmacyIds.add(pendingPharm.getId());

            ResponseEntity<String> pendingQueue = rest.exchange(
                    "/api/admin/organizations/pending",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokAdmin)),
                    String.class
            );
            assertEquals(HttpStatus.OK, pendingQueue.getStatusCode());
            String queueBody = pendingQueue.getBody();
            assertNotNull(queueBody);
            assertTrue(queueBody.contains(partnerReq.getId().toString()));
            assertTrue(queueBody.contains(pendingPharm.getId().toString()));

            ResponseEntity<String> approveHosp = rest.exchange(
                    "/api/admin/organizations/HOSPITAL_PARTNER/" + partnerReq.getId() + "/verify",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("approved", true, "notes", "Verified in IT"), bearerJsonHeaders(tokAdmin)),
                    String.class
            );
            assertEquals(HttpStatus.OK, approveHosp.getStatusCode());
            JsonNode approveHospJson = objectMapper.readTree(approveHosp.getBody());
            assertEquals("APPROVED", approveHospJson.get("verificationStatus").asText());
            UUID linkedHospId = UUID.fromString(approveHospJson.get("linkedHospitalId").asText());
            createdHospitalIds.add(linkedHospId);

            // Newly verified hospital partner can now query /api/hospitals/me/cases
            ResponseEntity<String> myCases = rest.exchange(
                    "/api/hospitals/me/cases",
                    HttpMethod.GET,
                    new HttpEntity<>(bearerJsonHeaders(tokHospApplicant)),
                    String.class
            );
            assertEquals(HttpStatus.OK, myCases.getStatusCode());
            assertEquals(linkedHospId.toString(), objectMapper.readTree(myCases.getBody()).get("hospitalId").asText());

            ResponseEntity<String> approvePharm = rest.exchange(
                    "/api/admin/organizations/PHARMACY/" + pendingPharm.getId() + "/verify",
                    HttpMethod.POST,
                    new HttpEntity<>(Map.of("approved", true, "notes", "Licensed pharmacy"), bearerJsonHeaders(tokAdmin)),
                    String.class
            );
            assertEquals(HttpStatus.OK, approvePharm.getStatusCode());
            assertEquals("VERIFIED", objectMapper.readTree(approvePharm.getBody()).get("verificationStatus").asText());
            assertTrue(pharmacies.findById(pendingPharm.getId()).orElseThrow().isVerified());
        } finally {
            cleanupEntities(List.of(), List.of(), List.of(), List.of(), List.of(), List.of(),
                    pharmacyIds, List.of(), labAppIds, labServiceIds, labIds, partnerReqIds, createdHospitalIds, userIds);
        }
    }

    private ResponseEntity<String> uploadPdf(UUID appId, String token, String filename, byte[] bytes) {
        HttpHeaders headers = new HttpHeaders();
        headers.setBearerAuth(token);
        headers.setContentType(MediaType.MULTIPART_FORM_DATA);

        ByteArrayResource resource = new ByteArrayResource(bytes) {
            @Override
            public String getFilename() {
                return filename;
            }
        };
        HttpHeaders filePartHeaders = new HttpHeaders();
        filePartHeaders.setContentType(MediaType.APPLICATION_PDF);
        HttpEntity<ByteArrayResource> fileEntity = new HttpEntity<>(resource, filePartHeaders);

        MultiValueMap<String, Object> body = new LinkedMultiValueMap<>();
        body.add("file", fileEntity);

        return rest.exchange(
                "/api/lab-appointments/" + appId + "/result-file",
                HttpMethod.POST,
                new HttpEntity<>(body, headers),
                String.class
        );
    }
}
