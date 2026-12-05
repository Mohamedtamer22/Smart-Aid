package com.smartaid.platform.healthcare;

import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.notification.NotificationCategory;
import com.smartaid.platform.notification.NotificationDispatchRequest;
import com.smartaid.platform.notification.NotificationDtos;
import com.smartaid.platform.notification.NotificationOrchestratorService;
import com.smartaid.platform.notification.NotificationPriority;
import com.smartaid.platform.notification.NotificationType;
import com.smartaid.platform.notification.UserNotificationPreferences;
import com.smartaid.platform.notification.UserNotificationPreferencesRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.stereotype.Service;

/**
 * Coordinates canonical healthcare workflow notifications (#17-#30) and portal STOMP broadcasts
 * via NotificationOrchestratorService while enforcing Zero-PHI push safety.
 */
@Service
public class HealthcareNotificationService {
    private final NotificationOrchestratorService orchestrator;
    private final UserAccountRepository users;
    private final BloodBankRepository bloodBanks;
    private final BloodDonorProfileRepository donorProfiles;
    private final PharmacyRepository pharmacies;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository providers;
    private final UserNotificationPreferencesRepository preferencesRepo;

    @Autowired
    public HealthcareNotificationService(
            NotificationOrchestratorService orchestrator,
            UserAccountRepository users,
            BloodBankRepository bloodBanks,
            BloodDonorProfileRepository donorProfiles,
            PharmacyRepository pharmacies,
            LaboratoryRepository laboratories,
            MedicalProviderRepository providers,
            UserNotificationPreferencesRepository preferencesRepo
    ) {
        this.orchestrator = orchestrator;
        this.users = users;
        this.bloodBanks = bloodBanks;
        this.donorProfiles = donorProfiles;
        this.pharmacies = pharmacies;
        this.laboratories = laboratories;
        this.providers = providers;
        this.preferencesRepo = preferencesRepo;
    }

    // #17 BLOOD_REQUEST_CREATED
    public void notifyBloodRequestCreated(BloodRequest req, UUID actorId) {
        if (orchestrator == null || req == null || req.getId() == null) {
            return;
        }
        String urgency = req.getUrgency() != null ? req.getUrgency().toUpperCase(Locale.ROOT) : "STANDARD";
        NotificationPriority priority = ("CRITICAL".equals(urgency) || "STAT".equals(urgency))
                ? NotificationPriority.CRITICAL
                : NotificationPriority.HIGH;

        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        Set<UUID> seen = new LinkedHashSet<>();

        for (UUID staffId : bloodBankStaffTargets(req.getBloodBankId())) {
            if (seen.add(staffId)) {
                recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        staffId, "/portals/blood-bank?request=" + req.getId(), true));
            }
        }

        // Preliminary compatible opted-in donors (Zero-PHI)
        for (UUID donorId : findOptedInCompatibleDonorIds(req.getBloodGroup(), req.getRequesterId())) {
            if (seen.add(donorId)) {
                recipients.add(new NotificationDispatchRequest.RecipientSpec(
                        donorId,
                        "Blood Support Needed Nearby",
                        "A blood request matches your preliminary donor profile. Open Smart Aid to review.",
                        "/healthcare/blood/requests/" + req.getId(),
                        true,
                        true
                ));
            }
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        if (req.getBloodBankId() != null) {
            addPortalBroadcast(broadcasts, "blood-bank", req.getBloodBankId(), "BLOOD_REQUEST_CREATED",
                    "BLOOD_REQUEST", req.getId(), "New blood request submitted (" + urgency + ")");
        } else if (bloodBanks != null) {
            for (BloodBank bank : bloodBanks.findByVerifiedTrueOrderByNameAsc()) {
                addPortalBroadcast(broadcasts, "blood-bank", bank.getId(), "BLOOD_REQUEST_CREATED",
                        "BLOOD_REQUEST", req.getId(), "New blood request submitted (" + urgency + ")");
            }
        }

        orchestrator.dispatch(new NotificationDispatchRequest(
                "BLOOD_REQUEST_CREATED:" + req.getId() + ":v1",
                "BLOOD_REQUEST_CREATED",
                NotificationType.BLOOD_REQUEST_CREATED,
                NotificationCategory.BLOOD,
                priority,
                "BLOOD_REQUEST",
                req.getId(),
                actorId,
                "New Blood Request (" + urgency + ")",
                "A new blood request requires attention. Open Smart Aid to review compatibility.",
                "/portals/blood-bank?request=" + req.getId(),
                Map.of("urgency", urgency, "unitsRequested", req.getUnitsRequested()),
                recipients,
                broadcasts
        ));
    }

    // #18 BLOOD_DONATION_OFFERED
    public void notifyBloodDonationOffered(BloodDonationOffer offer, UUID donorId) {
        if (orchestrator == null || offer == null || offer.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = bloodBankStaffTargets(offer.getBloodBankId()).stream()
                .map(uid -> new NotificationDispatchRequest.RecipientSpec(
                        uid, null, null, "/portals/blood-bank?offer=" + offer.getId(), true, false))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        if (offer.getBloodBankId() != null) {
            addPortalBroadcast(broadcasts, "blood-bank", offer.getBloodBankId(), "BLOOD_DONATION_OFFERED",
                    "BLOOD_DONATION_OFFER", offer.getId(), "New blood donation offer received");
        } else if (bloodBanks != null) {
            for (BloodBank bank : bloodBanks.findByVerifiedTrueOrderByNameAsc()) {
                addPortalBroadcast(broadcasts, "blood-bank", bank.getId(), "BLOOD_DONATION_OFFERED",
                        "BLOOD_DONATION_OFFER", offer.getId(), "New blood donation offer received");
            }
        }

        orchestrator.dispatch(new NotificationDispatchRequest(
                "BLOOD_DONATION_OFFERED:" + offer.getId() + ":v1",
                "BLOOD_DONATION_OFFERED",
                NotificationType.BLOOD_DONATION_OFFERED,
                NotificationCategory.BLOOD,
                NotificationPriority.NORMAL,
                "BLOOD_DONATION_OFFER",
                offer.getId(),
                donorId,
                "New Blood Donation Offer",
                "A volunteer donor offered to donate blood. Review and schedule screening in the blood bank portal.",
                "/portals/blood-bank?offer=" + offer.getId(),
                Map.of("unitsOffered", offer.getUnitsOffered()),
                recipients,
                broadcasts
        ));
    }

    // #19 BLOOD_REQUEST_UPDATED
    public void notifyBloodRequestUpdated(BloodRequest req, UUID actorId) {
        if (orchestrator == null || req == null || req.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = req.getRequesterId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        req.getRequesterId(), "/healthcare/blood/requests/" + req.getId(), true))
                : List.of();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        if (req.getBloodBankId() != null) {
            addPortalBroadcast(broadcasts, "blood-bank", req.getBloodBankId(), "BLOOD_REQUEST_UPDATED",
                    "BLOOD_REQUEST", req.getId(), "Blood request status updated to " + req.getStatus());
        }

        orchestrator.dispatch(new NotificationDispatchRequest(
                "BLOOD_REQUEST_UPDATED:" + req.getId() + ":" + req.getStatus() + ":" + Instant.now().toEpochMilli(),
                "BLOOD_REQUEST_UPDATED",
                NotificationType.BLOOD_REQUEST_UPDATED,
                NotificationCategory.BLOOD,
                NotificationPriority.HIGH,
                "BLOOD_REQUEST",
                req.getId(),
                actorId,
                "Blood Request Updated",
                "Your blood request status is now " + req.getStatus() + ".",
                "/healthcare/blood/requests/" + req.getId(),
                Map.of("status", req.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #20 BLOOD_DONATION_CONFIRMED
    public void notifyBloodDonationConfirmed(BloodDonationOffer offer, UUID actorId) {
        if (orchestrator == null || offer == null || offer.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = offer.getDonorUserId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        offer.getDonorUserId(), "/healthcare/blood/offers/" + offer.getId(), true))
                : List.of();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        if (offer.getBloodBankId() != null) {
            addPortalBroadcast(broadcasts, "blood-bank", offer.getBloodBankId(), "BLOOD_DONATION_CONFIRMED",
                    "BLOOD_DONATION_OFFER", offer.getId(), "Donation offer status updated to " + offer.getStatus());
        }

        orchestrator.dispatch(new NotificationDispatchRequest(
                "BLOOD_DONATION_CONFIRMED:" + offer.getId() + ":" + offer.getStatus() + ":" + Instant.now().toEpochMilli(),
                "BLOOD_DONATION_CONFIRMED",
                NotificationType.BLOOD_DONATION_CONFIRMED,
                NotificationCategory.BLOOD,
                NotificationPriority.NORMAL,
                "BLOOD_DONATION_OFFER",
                offer.getId(),
                actorId,
                "Blood Donation Offer Updated",
                "Your blood donation offer status is now " + offer.getStatus() + ".",
                "/healthcare/blood/offers/" + offer.getId(),
                Map.of("status", offer.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #21 MEDICINE_ORDER_CREATED
    public void notifyMedicineOrderCreated(MedicineOrder order, UUID actorId) {
        if (orchestrator == null || order == null || order.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = pharmacyStaffTargets(order.getPharmacyId()).stream()
                .map(uid -> NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        uid, "/portals/pharmacy?order=" + order.getId(), true))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "pharmacy", order.getPharmacyId(), "MEDICINE_ORDER_CREATED",
                "MEDICINE_ORDER", order.getId(), "New pharmacy order received (" + order.getOrderStatus() + ")");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "MEDICINE_ORDER_CREATED:" + order.getId() + ":v1",
                "MEDICINE_ORDER_CREATED",
                NotificationType.MEDICINE_ORDER_CREATED,
                NotificationCategory.PHARMACY,
                NotificationPriority.NORMAL,
                "MEDICINE_ORDER",
                order.getId(),
                actorId,
                "New Pharmacy Order",
                "A new pharmacy order has been received and is awaiting review.",
                "/portals/pharmacy?order=" + order.getId(),
                Map.of("orderStatus", order.getOrderStatus()),
                recipients,
                broadcasts
        ));
    }

    // #22 MEDICINE_ORDER_UPDATED
    public void notifyMedicineOrderUpdated(MedicineOrder order, UUID actorId, String statusToken) {
        if (orchestrator == null || order == null || order.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = order.getUserId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        order.getUserId(), "/healthcare/pharmacy/orders/" + order.getId(), true))
                : List.of();

        String effectiveStatus = statusToken != null ? statusToken : order.getOrderStatus();
        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "pharmacy", order.getPharmacyId(), "MEDICINE_ORDER_UPDATED",
                "MEDICINE_ORDER", order.getId(), "Pharmacy order updated (" + effectiveStatus + ")");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "MEDICINE_ORDER_UPDATED:" + order.getId() + ":" + effectiveStatus + ":" + Instant.now().toEpochMilli(),
                "MEDICINE_ORDER_UPDATED",
                NotificationType.MEDICINE_ORDER_UPDATED,
                NotificationCategory.PHARMACY,
                NotificationPriority.NORMAL,
                "MEDICINE_ORDER",
                order.getId(),
                actorId,
                "Pharmacy Order Updated",
                "Your pharmacy order status has been updated. Open Smart Aid for details.",
                "/healthcare/pharmacy/orders/" + order.getId(),
                Map.of("status", effectiveStatus),
                recipients,
                broadcasts
        ));
    }

    // #23 MEDICINE_DONATION_OFFERED
    public void notifyMedicineDonationOffered(MedicineDonation donation, UUID donorId) {
        if (orchestrator == null || donation == null || donation.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = pharmacyStaffTargets(donation.getPharmacyId()).stream()
                .map(uid -> new NotificationDispatchRequest.RecipientSpec(
                        uid, null, null, "/portals/pharmacy?donation=" + donation.getId(), true, false))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "pharmacy", donation.getPharmacyId(), "MEDICINE_DONATION_OFFERED",
                "MEDICINE_DONATION", donation.getId(), "New medicine donation submitted for pharmacy inspection");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "MEDICINE_DONATION_OFFERED:" + donation.getId() + ":v1",
                "MEDICINE_DONATION_OFFERED",
                NotificationType.MEDICINE_DONATION_OFFERED,
                NotificationCategory.PHARMACY,
                NotificationPriority.NORMAL,
                "MEDICINE_DONATION",
                donation.getId(),
                donorId,
                "New Medicine Donation Submitted",
                "A sealed medicine donation has been submitted to your pharmacy for physical inspection.",
                "/portals/pharmacy?donation=" + donation.getId(),
                Map.of("status", donation.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #24 MEDICINE_DONATION_REVIEWED
    public void notifyMedicineDonationReviewed(MedicineDonation donation, UUID actorId) {
        if (orchestrator == null || donation == null || donation.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = donation.getDonorUserId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        donation.getDonorUserId(), "/healthcare/pharmacy/donations/" + donation.getId(), true))
                : List.of();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "pharmacy", donation.getPharmacyId(), "MEDICINE_DONATION_REVIEWED",
                "MEDICINE_DONATION", donation.getId(), "Medicine donation reviewed (" + donation.getStatus() + ")");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "MEDICINE_DONATION_REVIEWED:" + donation.getId() + ":" + donation.getStatus() + ":" + Instant.now().toEpochMilli(),
                "MEDICINE_DONATION_REVIEWED",
                NotificationType.MEDICINE_DONATION_REVIEWED,
                NotificationCategory.PHARMACY,
                NotificationPriority.NORMAL,
                "MEDICINE_DONATION",
                donation.getId(),
                actorId,
                "Medicine Donation Reviewed",
                "The receiving pharmacy updated your donation status to " + donation.getStatus() + ".",
                "/healthcare/pharmacy/donations/" + donation.getId(),
                Map.of("status", donation.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #25 MEDICINE_ASSISTANCE_UPDATED (Zero-PHI: anonymized donor notice without beneficiary identity)
    public void notifyMedicineAssistanceUpdated(MedicineAssistanceRequest req, MedicineDonation donation, UUID actorId) {
        if (orchestrator == null || req == null || req.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        if (req.getBeneficiaryUserId() != null) {
            recipients.add(new NotificationDispatchRequest.RecipientSpec(
                    req.getBeneficiaryUserId(),
                    "Medicine Assistance Updated",
                    "There is an update on your medicine assistance case in Smart Aid.",
                    "/healthcare/pharmacy/assistance/" + req.getId(),
                    true,
                    true
            ));
        }
        if (donation != null && donation.getDonorUserId() != null
                && !donation.getDonorUserId().equals(req.getBeneficiaryUserId())) {
            recipients.add(new NotificationDispatchRequest.RecipientSpec(
                    donation.getDonorUserId(),
                    "Donated Medicine Allocated",
                    "A verified pharmacy allocated donated medicine from your contribution to a verified request.",
                    "/healthcare/pharmacy/donations/" + donation.getId(),
                    true,
                    true
            ));
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        if (req.getPharmacyId() != null) {
            addPortalBroadcast(broadcasts, "pharmacy", req.getPharmacyId(), "MEDICINE_ASSISTANCE_UPDATED",
                    "MEDICINE_ASSISTANCE_REQUEST", req.getId(), "Assistance request status: " + req.getStatus());
        }

        orchestrator.dispatch(new NotificationDispatchRequest(
                "MEDICINE_ASSISTANCE_UPDATED:" + req.getId() + ":" + req.getStatus() + ":" + Instant.now().toEpochMilli(),
                "MEDICINE_ASSISTANCE_UPDATED",
                NotificationType.MEDICINE_ASSISTANCE_UPDATED,
                NotificationCategory.PHARMACY,
                NotificationPriority.NORMAL,
                "MEDICINE_ASSISTANCE_REQUEST",
                req.getId(),
                actorId,
                "Medicine Assistance Updated",
                "There is an update on your medicine assistance case in Smart Aid.",
                "/healthcare/pharmacy/assistance/" + req.getId(),
                Map.of("status", req.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #26 LAB_APPOINTMENT_CREATED
    public void notifyLabAppointmentCreated(LabAppointment app, UUID patientId) {
        if (orchestrator == null || app == null || app.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = labStaffTargets(app.getLaboratoryId()).stream()
                .map(uid -> new NotificationDispatchRequest.RecipientSpec(
                        uid, null, null, "/portals/laboratory?appointment=" + app.getId(), true, false))
                .toList();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "laboratory", app.getLaboratoryId(), "LAB_APPOINTMENT_CREATED",
                "LAB_APPOINTMENT", app.getId(), "New laboratory appointment booked");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "LAB_APPOINTMENT_CREATED:" + app.getId() + ":v1",
                "LAB_APPOINTMENT_CREATED",
                NotificationType.LAB_APPOINTMENT_CREATED,
                NotificationCategory.LAB,
                NotificationPriority.NORMAL,
                "LAB_APPOINTMENT",
                app.getId(),
                patientId,
                "New Laboratory Appointment",
                "A patient booked a laboratory appointment. Open the laboratory portal to review.",
                "/portals/laboratory?appointment=" + app.getId(),
                Map.of("status", app.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #27 LAB_APPOINTMENT_UPDATED
    public void notifyLabAppointmentUpdated(LabAppointment app, UUID actorId) {
        if (orchestrator == null || app == null || app.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = app.getUserId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        app.getUserId(), "/healthcare/labs/appointments/" + app.getId(), true))
                : List.of();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "laboratory", app.getLaboratoryId(), "LAB_APPOINTMENT_UPDATED",
                "LAB_APPOINTMENT", app.getId(), "Lab appointment status updated to " + app.getStatus());

        orchestrator.dispatch(new NotificationDispatchRequest(
                "LAB_APPOINTMENT_UPDATED:" + app.getId() + ":" + app.getStatus() + ":" + Instant.now().toEpochMilli(),
                "LAB_APPOINTMENT_UPDATED",
                NotificationType.LAB_APPOINTMENT_UPDATED,
                NotificationCategory.LAB,
                NotificationPriority.NORMAL,
                "LAB_APPOINTMENT",
                app.getId(),
                actorId,
                "Laboratory Appointment Updated",
                "Your laboratory appointment status is now " + app.getStatus() + ".",
                "/healthcare/labs/appointments/" + app.getId(),
                Map.of("status", app.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #28 LAB_RESULT_AVAILABLE (Zero-PHI: never carry lab values in title/body)
    public void notifyLabResultAvailable(LabAppointment app, UUID actorId) {
        if (orchestrator == null || app == null || app.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = app.getUserId() != null
                ? List.of(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        app.getUserId(), "/healthcare/labs/appointments/" + app.getId(), true))
                : List.of();

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "laboratory", app.getLaboratoryId(), "LAB_RESULT_AVAILABLE",
                "LAB_APPOINTMENT", app.getId(), "Laboratory report published");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "LAB_RESULT_AVAILABLE:" + app.getId() + ":" + Instant.now().toEpochMilli(),
                "LAB_RESULT_AVAILABLE",
                NotificationType.LAB_RESULT_AVAILABLE,
                NotificationCategory.LAB,
                NotificationPriority.HIGH,
                "LAB_APPOINTMENT",
                app.getId(),
                actorId,
                "Laboratory Result Ready",
                "A new laboratory report is available in your Smart Aid account.",
                "/healthcare/labs/appointments/" + app.getId(),
                Map.of("status", app.getStatus()),
                recipients,
                broadcasts
        ));
    }

    // #29 PROVIDER_APPOINTMENT_CREATED
    public void notifyProviderAppointmentCreated(ProviderAppointment app, MedicalProvider provider, UUID patientId) {
        if (orchestrator == null || app == null || app.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        if (provider != null && provider.getOwnerUserId() != null) {
            recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                    provider.getOwnerUserId(), "/portals/doctor?appointment=" + app.getId(), true));
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "doctor", app.getProviderId(), "PROVIDER_APPOINTMENT_CREATED",
                "PROVIDER_APPOINTMENT", app.getId(), "New consultation appointment booked");

        orchestrator.dispatch(new NotificationDispatchRequest(
                "PROVIDER_APPOINTMENT_CREATED:" + app.getId() + ":v1",
                "PROVIDER_APPOINTMENT_CREATED",
                NotificationType.PROVIDER_APPOINTMENT_CREATED,
                NotificationCategory.PROVIDER,
                NotificationPriority.NORMAL,
                "PROVIDER_APPOINTMENT",
                app.getId(),
                patientId,
                "New Patient Consultation",
                "A new patient appointment has been scheduled in your provider portal.",
                "/portals/doctor?appointment=" + app.getId(),
                Map.of("appointmentType", app.getAppointmentType()),
                recipients,
                broadcasts
        ));
    }

    // #30 PROVIDER_APPOINTMENT_UPDATED
    public void notifyProviderAppointmentUpdated(ProviderAppointment app, MedicalProvider provider, UUID actorId) {
        if (orchestrator == null || app == null || app.getId() == null) {
            return;
        }
        List<NotificationDispatchRequest.RecipientSpec> recipients = new ArrayList<>();
        boolean actorIsPatient = actorId != null && actorId.equals(app.getUserId());
        if (actorIsPatient) {
            if (provider != null && provider.getOwnerUserId() != null) {
                recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                        provider.getOwnerUserId(), "/portals/doctor?appointment=" + app.getId(), true));
            }
        } else if (app.getUserId() != null) {
            recipients.add(NotificationDispatchRequest.RecipientSpec.withActionRoute(
                    app.getUserId(), "/healthcare/providers/appointments/" + app.getId(), true));
        }

        List<NotificationDispatchRequest.TopicBroadcast> broadcasts = new ArrayList<>();
        addPortalBroadcast(broadcasts, "doctor", app.getProviderId(), "PROVIDER_APPOINTMENT_UPDATED",
                "PROVIDER_APPOINTMENT", app.getId(), "Provider appointment status: " + app.getStatus());

        orchestrator.dispatch(new NotificationDispatchRequest(
                "PROVIDER_APPOINTMENT_UPDATED:" + app.getId() + ":" + app.getStatus() + ":" + Instant.now().toEpochMilli(),
                "PROVIDER_APPOINTMENT_UPDATED",
                NotificationType.PROVIDER_APPOINTMENT_UPDATED,
                NotificationCategory.PROVIDER,
                NotificationPriority.NORMAL,
                "PROVIDER_APPOINTMENT",
                app.getId(),
                actorId,
                "Consultation Appointment Updated",
                "A provider appointment status has been updated. Open Smart Aid for details.",
                actorIsPatient ? "/portals/doctor?appointment=" + app.getId()
                        : "/healthcare/providers/appointments/" + app.getId(),
                Map.of("status", app.getStatus()),
                recipients,
                broadcasts
        ));
    }

    private Set<UUID> bloodBankStaffTargets(UUID bloodBankId) {
        Set<UUID> ids = new LinkedHashSet<>();
        if (bloodBanks != null) {
            if (bloodBankId != null) {
                bloodBanks.findById(bloodBankId)
                        .map(BloodBank::getOwnerUserId)
                        .ifPresent(ids::add);
            } else {
                bloodBanks.findByVerifiedTrueOrderByNameAsc().stream()
                        .map(BloodBank::getOwnerUserId)
                        .filter(java.util.Objects::nonNull)
                        .forEach(ids::add);
            }
        }
        if (ids.isEmpty() && users != null) {
            ids.addAll(users.findEnabledUserIdsByRoleCodes(List.of("BLOOD_BANK_STAFF")));
        }
        return ids;
    }

    private Set<UUID> pharmacyStaffTargets(UUID pharmacyId) {
        Set<UUID> ids = new LinkedHashSet<>();
        if (pharmacies != null && pharmacyId != null) {
            pharmacies.findById(pharmacyId)
                    .map(Pharmacy::getOwnerUserId)
                    .ifPresent(ids::add);
        }
        return ids;
    }

    private Set<UUID> labStaffTargets(UUID labId) {
        Set<UUID> ids = new LinkedHashSet<>();
        if (laboratories != null && labId != null) {
            laboratories.findById(labId)
                    .map(Laboratory::getOwnerUserId)
                    .ifPresent(ids::add);
        }
        return ids;
    }

    private List<UUID> findOptedInCompatibleDonorIds(String recipientGroup, UUID requesterId) {
        if (donorProfiles == null) {
            return List.of();
        }
        List<String> compatibleGroups = BloodCompatibility.compatibleDonorGroupsForRecipient(recipientGroup);
        if (compatibleGroups.isEmpty()) {
            return List.of();
        }
        List<BloodDonorProfile> candidates = donorProfiles
                .findByAvailableTrueAndEligibilityDisclaimerAcceptedTrueAndReportedBloodGroupIn(compatibleGroups);
        if (candidates.isEmpty()) {
            return List.of();
        }
        Set<UUID> candidateIds = candidates.stream()
                .map(BloodDonorProfile::getUserId)
                .filter(id -> id != null && !id.equals(requesterId))
                .collect(Collectors.toCollection(LinkedHashSet::new));
        if (candidateIds.isEmpty()) {
            return List.of();
        }
        Map<UUID, UserNotificationPreferences> prefsMap = preferencesRepo != null
                ? preferencesRepo.findAllById(candidateIds).stream()
                        .collect(Collectors.toMap(UserNotificationPreferences::getUserId, Function.identity()))
                : Map.of();
        return candidateIds.stream()
                .filter(id -> {
                    UserNotificationPreferences prefs = prefsMap.get(id);
                    return prefs == null || prefs.isBloodDonationAlertsEnabled();
                })
                .toList();
    }

    private void addPortalBroadcast(
            List<NotificationDispatchRequest.TopicBroadcast> broadcasts,
            String portalType,
            UUID organizationId,
            String eventType,
            String entityType,
            UUID entityId,
            String summary
    ) {
        if (organizationId == null || entityId == null) {
            return;
        }
        broadcasts.add(new NotificationDispatchRequest.TopicBroadcast(
                "/topic/portals/" + portalType + "/" + organizationId,
                new NotificationDtos.PortalQueueEnvelope(
                        eventType,
                        portalType,
                        organizationId.toString(),
                        entityType,
                        entityId.toString(),
                        summary,
                        Instant.now()
                )
        ));
    }
}
