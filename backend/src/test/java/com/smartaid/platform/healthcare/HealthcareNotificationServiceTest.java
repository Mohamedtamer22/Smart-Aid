package com.smartaid.platform.healthcare;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.notification.NotificationCategory;
import com.smartaid.platform.notification.NotificationDispatchRequest;
import com.smartaid.platform.notification.NotificationOrchestratorService;
import com.smartaid.platform.notification.NotificationPriority;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.notification.UserNotificationPreferences;
import com.smartaid.platform.notification.UserNotificationPreferencesRepository;
import java.lang.reflect.Field;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;

class HealthcareNotificationServiceTest {
    private NotificationOrchestratorService orchestrator;
    private UserAccountRepository users;
    private BloodBankRepository bloodBanks;
    private BloodDonorProfileRepository donorProfiles;
    private PharmacyRepository pharmacies;
    private LaboratoryRepository laboratories;
    private MedicalProviderRepository providers;
    private UserNotificationPreferencesRepository preferencesRepo;
    private HealthcareNotificationService service;

    @BeforeEach
    void setUp() {
        orchestrator = mock(NotificationOrchestratorService.class);
        users = mock(UserAccountRepository.class);
        bloodBanks = mock(BloodBankRepository.class);
        donorProfiles = mock(BloodDonorProfileRepository.class);
        pharmacies = mock(PharmacyRepository.class);
        laboratories = mock(LaboratoryRepository.class);
        providers = mock(MedicalProviderRepository.class);
        preferencesRepo = mock(UserNotificationPreferencesRepository.class);
        service = new HealthcareNotificationService(
                orchestrator, users, bloodBanks, donorProfiles, pharmacies, laboratories, providers, preferencesRepo
        );
    }

    private void setId(Object target, UUID id) throws Exception {
        Field f = target.getClass().getDeclaredField("id");
        f.setAccessible(true);
        f.set(target, id);
    }

    @Test
    void emits_blood_events_17_to_20_with_compatible_donor_targeting_and_portal_broadcast() throws Exception {
        UUID requesterId = UUID.randomUUID();
        UUID bankId = UUID.randomUUID();
        UUID bankStaffId = UUID.randomUUID();
        UUID optedInDonorId = UUID.randomUUID();
        UUID optedOutDonorId = UUID.randomUUID();
        UUID reqId = UUID.randomUUID();
        UUID offerId = UUID.randomUUID();

        BloodBank bank = new BloodBank("Central Blood Bank", "Dokki", 30.0, 31.2, "555", true);
        setId(bank, bankId);
        bank.setOwnerUserId(bankStaffId);
        when(bloodBanks.findById(bankId)).thenReturn(OptionalOrEmpty(bank));

        BloodDonorProfile d1 = new BloodDonorProfile(optedInDonorId, "O-", true, true);
        BloodDonorProfile d2 = new BloodDonorProfile(optedOutDonorId, "O-", true, true);
        when(donorProfiles.findByAvailableTrueAndEligibilityDisclaimerAcceptedTrueAndReportedBloodGroupIn(List.of("O-")))
                .thenReturn(List.of(d1, d2));

        UserNotificationPreferences optedOutPrefs = UserNotificationPreferences.defaults(optedOutDonorId);
        optedOutPrefs.setBloodDonationAlertsEnabled(false);
        when(preferencesRepo.findAllById(any())).thenReturn(List.of(optedOutPrefs));

        BloodRequest req = new BloodRequest(requesterId, bankId, null, "O-", 2, "STAT");
        setId(req, reqId);
        service.notifyBloodRequestCreated(req, requesterId);

        BloodDonationOffer offer = new BloodDonationOffer(optedInDonorId, bankId, reqId, "O-", 1, Instant.now());
        setId(offer, offerId);
        service.notifyBloodDonationOffered(offer, optedInDonorId);
        req.setStatus("ALLOCATED");
        service.notifyBloodRequestUpdated(req, bankStaffId);
        offer.setStatus("COMPLETED");
        service.notifyBloodDonationConfirmed(offer, bankStaffId);

        ArgumentCaptor<NotificationDispatchRequest> captor = ArgumentCaptor.forClass(NotificationDispatchRequest.class);
        verify(orchestrator, times(4)).dispatch(captor.capture());
        List<NotificationDispatchRequest> dispatched = captor.getAllValues();

        NotificationDispatchRequest ev17 = dispatched.get(0);
        assertEquals("BLOOD_REQUEST_CREATED", ev17.eventType());
        assertEquals(NotificationType.BLOOD_REQUEST_CREATED, ev17.notificationType());
        assertEquals(NotificationPriority.CRITICAL, ev17.priority());
        assertEquals(NotificationCategory.BLOOD, ev17.category());
        assertTrue(ev17.recipients().stream().anyMatch(r -> r.userId().equals(bankStaffId)));
        assertTrue(ev17.recipients().stream().anyMatch(r -> r.userId().equals(optedInDonorId)));
        assertFalse(ev17.recipients().stream().anyMatch(r -> r.userId().equals(optedOutDonorId)));
        assertEquals("/topic/portals/blood-bank/" + bankId, ev17.topicBroadcasts().get(0).destination());

        assertEquals("BLOOD_DONATION_OFFERED", dispatched.get(1).eventType());
        assertEquals("BLOOD_REQUEST_UPDATED", dispatched.get(2).eventType());
        assertEquals("BLOOD_DONATION_CONFIRMED", dispatched.get(3).eventType());
    }

    @Test
    void emits_pharmacy_events_21_to_25_with_zero_phi_and_anonymized_donor_notice() throws Exception {
        UUID pharmacyId = UUID.randomUUID();
        UUID pharmacistId = UUID.randomUUID();
        UUID patientId = UUID.randomUUID();
        UUID donorId = UUID.randomUUID();

        Pharmacy ph = new Pharmacy("Nile Pharmacy", "Tahrir", 30.0, 31.2, "123", "24/7", true, true);
        setId(ph, pharmacyId);
        ph.setOwnerUserId(pharmacistId);
        when(pharmacies.findById(pharmacyId)).thenReturn(java.util.Optional.of(ph));

        MedicineOrder order = new MedicineOrder(patientId, pharmacyId, UUID.randomUUID(), 1, false, null);
        setId(order, UUID.randomUUID());
        service.notifyMedicineOrderCreated(order, patientId);
        order.setOrderStatus("APPROVED");
        service.notifyMedicineOrderUpdated(order, pharmacistId, "APPROVED");

        MedicineDonation donation = new MedicineDonation(
                donorId, pharmacyId, null, "Amoxicillin 500mg", "Amoxicillin", "Capsule", "500mg",
                10, "B1", LocalDate.now().plusMonths(6), true, true
        );
        setId(donation, UUID.randomUUID());
        service.notifyMedicineDonationOffered(donation, donorId);
        donation.setStatus("APPROVED_STOCKED");
        service.notifyMedicineDonationReviewed(donation, pharmacistId);

        MedicineAssistanceRequest assistance = new MedicineAssistanceRequest(
                patientId, pharmacyId, null, "Amoxicillin 500mg", 2, "RX-123", "Urgent"
        );
        setId(assistance, UUID.randomUUID());
        assistance.setStatus("ALLOCATED");
        service.notifyMedicineAssistanceUpdated(assistance, donation, pharmacistId);

        ArgumentCaptor<NotificationDispatchRequest> captor = ArgumentCaptor.forClass(NotificationDispatchRequest.class);
        verify(orchestrator, times(5)).dispatch(captor.capture());
        List<NotificationDispatchRequest> dispatched = captor.getAllValues();

        assertEquals("MEDICINE_ORDER_CREATED", dispatched.get(0).eventType());
        assertEquals("MEDICINE_ORDER_UPDATED", dispatched.get(1).eventType());
        assertEquals("MEDICINE_DONATION_OFFERED", dispatched.get(2).eventType());
        assertEquals("MEDICINE_DONATION_REVIEWED", dispatched.get(3).eventType());

        NotificationDispatchRequest ev25 = dispatched.get(4);
        assertEquals("MEDICINE_ASSISTANCE_UPDATED", ev25.eventType());
        assertEquals(2, ev25.recipients().size());
        // Zero-PHI check: donor notice must NOT contain drug name or patient identity
        String donorNotice = ev25.recipients().get(1).bodyOverride();
        assertFalse(donorNotice.contains("Amoxicillin"));
    }

    @Test
    void emits_lab_events_26_to_28_and_provider_events_29_to_30() throws Exception {
        UUID labId = UUID.randomUUID();
        UUID labStaffId = UUID.randomUUID();
        UUID patientId = UUID.randomUUID();
        UUID providerId = UUID.randomUUID();
        UUID doctorId = UUID.randomUUID();

        Laboratory lab = new Laboratory("Cairo Lab", "Dokki", 30.0, 31.2, "123", true);
        setId(lab, labId);
        lab.setOwnerUserId(labStaffId);
        when(laboratories.findById(labId)).thenReturn(java.util.Optional.of(lab));

        LabAppointment labApp = new LabAppointment(patientId, labId, UUID.randomUUID(), Instant.now());
        setId(labApp, UUID.randomUUID());
        service.notifyLabAppointmentCreated(labApp, patientId);
        labApp.setStatus("IN_PROGRESS");
        service.notifyLabAppointmentUpdated(labApp, labStaffId);
        labApp.setStatus("COMPLETED");
        labApp.setResultSummary("Troponin-I: 2.4 ng/mL CRITICAL");
        service.notifyLabResultAvailable(labApp, labStaffId);

        MedicalProvider provider = new MedicalProvider("Dr. Amina", "DOCTOR", "Cardiology", "Cairo", 30.0, 31.2, "123", true, true);
        setId(provider, providerId);
        provider.setOwnerUserId(doctorId);
        ProviderAppointment provApp = new ProviderAppointment(patientId, providerId, Instant.now(), "TELEMEDICINE", "Chest pain");
        setId(provApp, UUID.randomUUID());
        service.notifyProviderAppointmentCreated(provApp, provider, patientId);
        provApp.setStatus("CONFIRMED");
        service.notifyProviderAppointmentUpdated(provApp, provider, doctorId);

        ArgumentCaptor<NotificationDispatchRequest> captor = ArgumentCaptor.forClass(NotificationDispatchRequest.class);
        verify(orchestrator, times(5)).dispatch(captor.capture());
        List<NotificationDispatchRequest> dispatched = captor.getAllValues();

        assertEquals("LAB_APPOINTMENT_CREATED", dispatched.get(0).eventType());
        assertEquals("LAB_APPOINTMENT_UPDATED", dispatched.get(1).eventType());
        NotificationDispatchRequest ev28 = dispatched.get(2);
        assertEquals("LAB_RESULT_AVAILABLE", ev28.eventType());
        assertFalse(ev28.defaultBody().contains("Troponin"));
        assertFalse(ev28.defaultBody().contains("2.4"));

        assertEquals("PROVIDER_APPOINTMENT_CREATED", dispatched.get(3).eventType());
        NotificationDispatchRequest ev30 = dispatched.get(4);
        assertEquals("PROVIDER_APPOINTMENT_UPDATED", ev30.eventType());
        assertEquals(patientId, ev30.recipients().get(0).userId());
    }

    private <T> java.util.Optional<T> OptionalOrEmpty(T val) {
        return java.util.Optional.ofNullable(val);
    }
}
