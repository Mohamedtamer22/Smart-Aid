package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.volunteer.SmartDispatchService;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class BloodBankService {
    private static final Set<String> VALID_BLOOD_GROUPS = Set.of("A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-");
    private static final Set<String> VALID_URGENCIES = Set.of("STANDARD", "ROUTINE", "URGENT", "STAT", "CRITICAL");

    public static final String PRELIMINARY_DONOR_DISCLAIMER =
            "Preliminary voluntary blood-donor registration only. Not a clinical clearance; formal screening and compatibility testing remain with licensed blood-bank clinicians.";
    public static final String PRELIMINARY_MATCH_DISCLAIMER =
            "Preliminary ABO/Rh compatibility estimate only. Formal crossmatch, infectious disease screening, and donor eligibility verification remain with licensed blood-bank clinicians.";

    private static final Map<String, Set<String>> REQUEST_TRANSITIONS = Map.of(
            "PENDING", Set.of("APPROVED", "ALLOCATED", "PARTIAL", "FULFILLED", "REJECTED", "CANCELLED"),
            "APPROVED", Set.of("ALLOCATED", "PARTIAL", "DISPATCHED", "FULFILLED", "REJECTED", "CANCELLED"),
            "ALLOCATED", Set.of("DISPATCHED", "FULFILLED", "CANCELLED"),
            "PARTIAL", Set.of("DISPATCHED", "FULFILLED", "CANCELLED"),
            "DISPATCHED", Set.of("FULFILLED", "CANCELLED"),
            "FULFILLED", Set.of(),
            "REJECTED", Set.of(),
            "CANCELLED", Set.of()
    );

    private static final Map<String, Set<String>> OFFER_TRANSITIONS = Map.of(
            "OFFERED", Set.of("SCHEDULED", "SCREENING_PENDING", "COMPLETED", "DEFERRED", "CANCELLED"),
            "SCHEDULED", Set.of("SCREENING_PENDING", "COMPLETED", "DEFERRED", "CANCELLED"),
            "SCREENING_PENDING", Set.of("COMPLETED", "DEFERRED", "CANCELLED"),
            "COMPLETED", Set.of(),
            "DEFERRED", Set.of(),
            "CANCELLED", Set.of()
    );

    private final BloodBankRepository bloodBanks;
    private final BloodInventoryRepository bloodInventories;
    private final BloodRequestRepository bloodRequests;
    private final BloodDonorProfileRepository donorProfiles;
    private final BloodDonationOfferRepository donationOffers;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final HealthcareNotificationService notifications;

    @Autowired
    public BloodBankService(
            BloodBankRepository bloodBanks,
            BloodInventoryRepository bloodInventories,
            BloodRequestRepository bloodRequests,
            BloodDonorProfileRepository donorProfiles,
            BloodDonationOfferRepository donationOffers,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            HealthcareNotificationService notifications
    ) {
        this.bloodBanks = bloodBanks;
        this.bloodInventories = bloodInventories;
        this.bloodRequests = bloodRequests;
        this.donorProfiles = donorProfiles;
        this.donationOffers = donationOffers;
        this.users = users;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.notifications = notifications;
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodBankResponse> listBloodBanks() {
        return bloodBanks.findByVerifiedTrueOrderByNameAsc().stream()
                .map(this::toBankResponse)
                .toList();
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.BloodBankResponse getBloodBank(UUID bankId) {
        return toBankResponse(findBank(bankId));
    }

    @Transactional
    public HealthcareDtos.BloodBankResponse createBloodBank(Authentication auth, HealthcareDtos.CreateBloodBankRequest req) {
        UUID actorId = orgGuard.userId(auth);
        BloodBank bank = new BloodBank(
                req.name().trim(),
                req.address().trim(),
                req.latitude(),
                req.longitude(),
                req.phone(),
                true
        );
        if (orgGuard.hasRole(auth, "BLOOD_BANK_STAFF")) {
            bank.setOwnerUserId(actorId);
        }
        bank.setVerificationStatus("VERIFIED");
        bank.setVerifiedBy(actorId);
        bank.setVerifiedAt(Instant.now());
        BloodBank saved = bloodBanks.save(bank);
        audit.record(actorId, "BLOOD_BANK_CREATED", "BLOOD_BANK", saved.getId());
        return toBankResponse(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodInventoryResponse> getBloodBankInventory(UUID bankId) {
        BloodBank bank = findBank(bankId);
        return bloodInventories.findByBloodBankIdOrderByBloodGroupAsc(bankId).stream()
                .map(inv -> toInventoryResponse(inv, bank.getName()))
                .toList();
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodInventoryResponse> searchBloodInventory(String bloodGroup) {
        List<BloodInventory> rows = (bloodGroup == null || bloodGroup.isBlank())
                ? bloodInventories.findAll()
                : bloodInventories.findByBloodGroupIgnoreCaseAndUnitsAvailableGreaterThan(normalizeBloodGroup(bloodGroup), 0);
        Map<UUID, String> bankNames = bankNameMap(rows.stream().map(BloodInventory::getBloodBankId).toList());
        return rows.stream()
                .map(inv -> toInventoryResponse(inv, bankNames.get(inv.getBloodBankId())))
                .toList();
    }

    @Transactional
    public HealthcareDtos.BloodInventoryResponse updateBloodInventory(
            Authentication auth,
            UUID bankId,
            String bloodGroup,
            int unitsAvailable
    ) {
        orgGuard.assertBloodBankOwner(auth, bankId);
        BloodBank bank = findBank(bankId);
        String normalized = normalizeBloodGroup(bloodGroup);
        BloodInventory inv = bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCase(bankId, normalized)
                .orElseGet(() -> new BloodInventory(bankId, normalized, unitsAvailable));
        inv.setUnitsAvailable(unitsAvailable);
        BloodInventory saved = bloodInventories.save(inv);
        audit.record(orgGuard.userId(auth), "BLOOD_INVENTORY_UPDATED", "BLOOD_INVENTORY", saved.getId());
        return toInventoryResponse(saved, bank.getName());
    }

    @Transactional
    public HealthcareDtos.BloodRequestResponse createBloodRequest(UUID actorId, HealthcareDtos.CreateBloodRequest req) {
        String normalized = normalizeBloodGroup(req.bloodGroup());
        if (req.bloodBankId() != null) {
            findBank(req.bloodBankId());
        }
        String urgency = normalizeUrgency(req.urgency());
        BloodRequest saved = bloodRequests.save(new BloodRequest(
                actorId, req.bloodBankId(), req.incidentId(), normalized, req.unitsRequested(), urgency
        ));
        audit.record(actorId, "BLOOD_REQUEST_CREATED", "BLOOD_REQUEST", saved.getId());
        if (notifications != null) {
            notifications.notifyBloodRequestCreated(saved, actorId);
        }
        return enrichBloodRequest(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodRequestResponse> listBloodRequests(Authentication auth) {
        UUID actorId = orgGuard.userId(auth);
        List<BloodRequest> list;
        if (orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "EMS") || orgGuard.hasRole(auth, "HOSPITAL")) {
            list = bloodRequests.findAllByOrderByCreatedAtDesc();
        } else if (orgGuard.hasRole(auth, "BLOOD_BANK_STAFF")) {
            Set<UUID> owned = orgGuard.ownedBloodBankIds(actorId);
            list = owned.isEmpty()
                    ? bloodRequests.findByRequesterIdOrderByCreatedAtDesc(actorId)
                    : bloodRequests.findByBloodBankIdInOrBloodBankIdIsNullOrderByCreatedAtDesc(owned);
        } else {
            list = bloodRequests.findByRequesterIdOrderByCreatedAtDesc(actorId);
        }
        return enrichBloodRequests(list);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.BloodRequestResponse getBloodRequest(Authentication auth, UUID reqId) {
        UUID actorId = orgGuard.userId(auth);
        BloodRequest req = findBloodRequest(reqId);
        boolean isOwner = req.getRequesterId().equals(actorId);
        boolean isBroadClinical = orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "EMS") || orgGuard.hasRole(auth, "HOSPITAL");
        boolean isBankStaff = orgGuard.hasRole(auth, "BLOOD_BANK_STAFF")
                && (req.getBloodBankId() == null || orgGuard.ownedBloodBankIds(actorId).contains(req.getBloodBankId()));
        if (!isOwner && !isBroadClinical && !isBankStaff) {
            throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You cannot inspect another user's blood request");
        }
        return enrichBloodRequest(req);
    }

    @Transactional
    public HealthcareDtos.BloodRequestResponse updateBloodRequestStatus(
            Authentication auth,
            UUID reqId,
            HealthcareDtos.UpdateStatusRequest request
    ) {
        UUID actorId = orgGuard.userId(auth);
        BloodRequest req = findBloodRequest(reqId);
        String nextStatus = request.status().trim().toUpperCase(Locale.ROOT);
        String currentStatus = req.getStatus() != null ? req.getStatus().toUpperCase(Locale.ROOT) : "PENDING";

        Set<String> allowed = REQUEST_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition blood request from " + currentStatus + " to " + nextStatus);
        }

        boolean selfCancelByRequester = "CANCELLED".equals(nextStatus)
                && req.getRequesterId().equals(actorId)
                && !orgGuard.hasRole(auth, "BLOOD_BANK_STAFF")
                && !orgGuard.isAdmin(auth);

        UUID targetBankId = req.getBloodBankId();
        if (targetBankId == null && request.bloodBankId() != null) {
            findBank(request.bloodBankId());
            targetBankId = request.bloodBankId();
        }
        if (targetBankId == null && !selfCancelByRequester && !"REJECTED".equals(nextStatus) && !"CANCELLED".equals(nextStatus)) {
            Set<UUID> owned = orgGuard.ownedBloodBankIds(actorId);
            if (!owned.isEmpty()) {
                targetBankId = owned.stream().sorted().findFirst().orElse(null);
            }
        }

        boolean needsStockDeduction = ("ALLOCATED".equals(nextStatus) || "FULFILLED".equals(nextStatus))
                && !req.isInventoryDeducted();

        if (!selfCancelByRequester) {
            if (targetBankId != null) {
                if (!orgGuard.isAdmin(auth) && !(orgGuard.hasRole(auth, "HOSPITAL") && !orgGuard.hasRole(auth, "BLOOD_BANK_STAFF"))) {
                    orgGuard.assertBloodBankOwner(auth, targetBankId);
                } else if (orgGuard.hasRole(auth, "BLOOD_BANK_STAFF") && !orgGuard.isAdmin(auth)) {
                    orgGuard.assertBloodBankOwner(auth, targetBankId);
                }
            } else if (needsStockDeduction) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "BLOOD_BANK_REQUIRED",
                        "A target bloodBankId is required to allocate or fulfill blood inventory");
            }
        }

        if (targetBankId != null && req.getBloodBankId() == null) {
            req.setBloodBankId(targetBankId);
        }

        if (needsStockDeduction) {
            BloodInventory inv = bloodInventories.findByBloodBankIdAndBloodGroupIgnoreCaseForUpdate(targetBankId, req.getBloodGroup())
                    .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                            "No verified " + req.getBloodGroup() + " stock is available at the selected blood bank"));
            if (inv.getUnitsAvailable() < req.getUnitsRequested()) {
                throw new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                        "Requested " + req.getUnitsRequested() + " unit(s) exceeds available stock (" + inv.getUnitsAvailable() + ")");
            }
            inv.setUnitsAvailable(inv.getUnitsAvailable() - req.getUnitsRequested());
            bloodInventories.save(inv);
            req.setInventoryDeducted(true);
        }

        req.setStatus(nextStatus);
        req.setReviewedBy(actorId);
        req.setReviewedAt(Instant.now());
        if ("REJECTED".equals(nextStatus) && request.note() != null && !request.note().isBlank()) {
            req.setRejectionReason(request.note().trim());
        }

        BloodRequest saved = bloodRequests.save(req);
        audit.record(actorId, "BLOOD_REQUEST_STATUS_UPDATED", "BLOOD_REQUEST", saved.getId(),
                Map.of("status", nextStatus, "inventoryDeducted", saved.isInventoryDeducted()));
        if (notifications != null) {
            notifications.notifyBloodRequestUpdated(saved, actorId);
        }
        return enrichBloodRequest(saved);
    }

    // ==================== PHASE 7: BLOOD DONOR PROFILE, OFFERS & MATCHING ====================

    @Transactional(readOnly = true)
    public HealthcareDtos.BloodDonorProfileResponse getMyDonorProfile(UUID userId) {
        BloodDonorProfile profile = donorProfiles.findById(userId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "DONOR_PROFILE_NOT_FOUND",
                        "Blood donor profile has not been registered yet"));
        return toDonorProfileResponse(profile);
    }

    @Transactional
    public HealthcareDtos.BloodDonorProfileResponse upsertMyDonorProfile(
            UUID userId,
            HealthcareDtos.BloodDonorProfileRequest req
    ) {
        if (!req.eligibilityDisclaimerAccepted()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "DISCLAIMER_REQUIRED",
                    "You must accept the preliminary blood donor eligibility disclaimer");
        }
        String group = normalizeBloodGroup(req.reportedBloodGroup());
        BloodDonorProfile profile = donorProfiles.findById(userId)
                .orElseGet(() -> new BloodDonorProfile(userId, group, Boolean.TRUE.equals(req.available()), true));
        profile.setReportedBloodGroup(group);
        profile.setAvailable(Boolean.TRUE.equals(req.available()));
        profile.setLastDonationDate(req.lastDonationDate());
        profile.setLatitude(req.latitude());
        profile.setLongitude(req.longitude());
        profile.setEligibilityDisclaimerAccepted(true);
        profile.setNotes(req.notes() != null ? req.notes().trim() : null);

        BloodDonorProfile saved = donorProfiles.save(profile);
        audit.record(userId, "BLOOD_DONOR_PROFILE_UPDATED", "BLOOD_DONOR_PROFILE", userId);
        return toDonorProfileResponse(saved);
    }

    @Transactional
    public HealthcareDtos.BloodDonationOfferResponse createDonationOffer(
            UUID donorId,
            HealthcareDtos.CreateBloodDonationOfferRequest req
    ) {
        String group = normalizeBloodGroup(req.reportedBloodGroup());
        if (req.bloodBankId() != null) {
            findBank(req.bloodBankId());
        }
        if (req.bloodRequestId() != null) {
            findBloodRequest(req.bloodRequestId());
        }
        BloodDonationOffer saved = donationOffers.save(new BloodDonationOffer(
                donorId,
                req.bloodBankId(),
                req.bloodRequestId(),
                group,
                req.unitsOffered(),
                req.appointmentAt()
        ));
        audit.record(donorId, "BLOOD_DONATION_OFFERED", "BLOOD_DONATION_OFFER", saved.getId());
        if (notifications != null) {
            notifications.notifyBloodDonationOffered(saved, donorId);
        }
        return enrichOffer(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodDonationOfferResponse> myDonationOffers(UUID donorId) {
        return enrichOffers(donationOffers.findByDonorUserIdOrderByCreatedAtDesc(donorId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.BloodDonationOfferResponse> listDonationOffers(
            Authentication auth,
            String status,
            UUID bloodBankId
    ) {
        UUID actorId = orgGuard.userId(auth);
        String normalizedStatus = status != null && !status.isBlank() ? status.trim().toUpperCase(Locale.ROOT) : null;

        if (bloodBankId != null) {
            if (orgGuard.hasRole(auth, "BLOOD_BANK_STAFF") && !orgGuard.isAdmin(auth)) {
                orgGuard.assertBloodBankOwner(auth, bloodBankId);
            }
            List<BloodDonationOffer> list = normalizedStatus != null
                    ? donationOffers.findByBloodBankIdAndStatusOrderByCreatedAtDesc(bloodBankId, normalizedStatus)
                    : donationOffers.findByBloodBankIdOrderByCreatedAtDesc(bloodBankId);
            return enrichOffers(list);
        }

        List<BloodDonationOffer> base;
        if (orgGuard.isAdmin(auth) || orgGuard.hasRole(auth, "HOSPITAL")) {
            base = normalizedStatus != null
                    ? donationOffers.findByStatusOrderByCreatedAtDesc(normalizedStatus)
                    : donationOffers.findAllByOrderByCreatedAtDesc();
        } else {
            Set<UUID> owned = orgGuard.ownedBloodBankIds(actorId);
            if (owned.isEmpty()) {
                return List.of();
            }
            base = donationOffers.findByBloodBankIdInOrBloodBankIdIsNullOrderByCreatedAtDesc(owned).stream()
                    .filter(o -> normalizedStatus == null || normalizedStatus.equalsIgnoreCase(o.getStatus()))
                    .toList();
        }
        return enrichOffers(base);
    }

    @Transactional
    public HealthcareDtos.BloodDonationOfferResponse updateDonationOfferStatus(
            Authentication auth,
            UUID offerId,
            HealthcareDtos.UpdateBloodOfferStatusRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        BloodDonationOffer offer = donationOffers.findById(offerId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "BLOOD_OFFER_NOT_FOUND", "Blood donation offer was not found"));

        String nextStatus = req.status().trim().toUpperCase(Locale.ROOT);
        String currentStatus = offer.getStatus() != null ? offer.getStatus().toUpperCase(Locale.ROOT) : "OFFERED";
        Set<String> allowed = OFFER_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition donation offer from " + currentStatus + " to " + nextStatus);
        }

        boolean donorSelfCancel = "CANCELLED".equals(nextStatus) && offer.getDonorUserId().equals(actorId);
        if (!donorSelfCancel) {
            if (!orgGuard.isAdmin(auth) && !orgGuard.hasRole(auth, "BLOOD_BANK_STAFF")) {
                throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "Blood bank staff authorization required");
            }
            if (offer.getBloodBankId() != null) {
                orgGuard.assertBloodBankOwner(auth, offer.getBloodBankId());
            } else if (!orgGuard.isAdmin(auth)) {
                Set<UUID> owned = orgGuard.ownedBloodBankIds(actorId);
                UUID resolved = owned.stream().sorted().findFirst().orElseThrow(() ->
                        new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not manage any verified blood bank"));
                offer.setBloodBankId(resolved);
            }
        }

        if (req.appointmentAt() != null) {
            offer.setAppointmentAt(req.appointmentAt());
        }
        if (req.staffNotes() != null && !req.staffNotes().isBlank()) {
            offer.setStaffNotes(req.staffNotes().trim());
        }
        offer.setStatus(nextStatus);
        if (!donorSelfCancel) {
            offer.setVerifiedBy(actorId);
        }

        if ("COMPLETED".equals(nextStatus) && Boolean.TRUE.equals(req.creditInventory())) {
            UUID targetBankId = offer.getBloodBankId();
            if (targetBankId == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "BLOOD_BANK_REQUIRED",
                        "A blood bank must be linked to credit completed donation inventory");
            }
            BloodInventory inv = bloodInventories
                    .findByBloodBankIdAndBloodGroupIgnoreCaseForUpdate(targetBankId, offer.getReportedBloodGroup())
                    .orElseGet(() -> new BloodInventory(targetBankId, offer.getReportedBloodGroup(), 0));
            inv.setUnitsAvailable(inv.getUnitsAvailable() + offer.getUnitsOffered());
            bloodInventories.save(inv);
        }

        BloodDonationOffer saved = donationOffers.save(offer);
        audit.record(actorId, "BLOOD_DONATION_OFFER_UPDATED", "BLOOD_DONATION_OFFER", saved.getId(),
                Map.of("status", nextStatus, "creditInventory", Boolean.TRUE.equals(req.creditInventory())));
        if (notifications != null) {
            notifications.notifyBloodDonationConfirmed(saved, actorId);
        }
        return enrichOffer(saved);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MatchingDonorsResponse getMatchingDonors(Authentication auth, UUID reqId) {
        BloodRequest req = findBloodRequest(reqId);
        if (orgGuard.hasRole(auth, "BLOOD_BANK_STAFF") && !orgGuard.isAdmin(auth) && req.getBloodBankId() != null) {
            orgGuard.assertBloodBankOwner(auth, req.getBloodBankId());
        }

        BloodBank bank = req.getBloodBankId() != null ? bloodBanks.findById(req.getBloodBankId()).orElse(null) : null;
        List<String> compatibleGroups = BloodCompatibility.compatibleDonorGroupsForRecipient(req.getBloodGroup());
        List<BloodDonorProfile> eligible = compatibleGroups.isEmpty()
                ? List.of()
                : donorProfiles.findByAvailableTrueAndEligibilityDisclaimerAcceptedTrueAndReportedBloodGroupIn(compatibleGroups);

        Map<String, Long> countsByGroup = new LinkedHashMap<>();
        for (String group : compatibleGroups) {
            countsByGroup.put(group, 0L);
        }
        for (BloodDonorProfile profile : eligible) {
            countsByGroup.merge(profile.getReportedBloodGroup(), 1L, Long::sum);
        }

        List<HealthcareDtos.MatchingDonorSummary> summaries = new ArrayList<>();
        int index = 1;
        for (BloodDonorProfile profile : eligible) {
            Double distanceKm = null;
            if (bank != null && profile.getLatitude() != null && profile.getLongitude() != null) {
                double rawKm = SmartDispatchService.haversineKm(
                        bank.getLatitude(), bank.getLongitude(),
                        profile.getLatitude(), profile.getLongitude());
                distanceKm = Math.round(rawKm * 10.0) / 10.0;
            }
            summaries.add(new HealthcareDtos.MatchingDonorSummary(
                    "Compatible Donor #" + index++,
                    profile.getReportedBloodGroup(),
                    req.getBloodGroup().equalsIgnoreCase(profile.getReportedBloodGroup()),
                    profile.getLastDonationDate(),
                    distanceKm
            ));
        }

        return new HealthcareDtos.MatchingDonorsResponse(
                req.getId(),
                req.getBloodGroup(),
                compatibleGroups,
                eligible.size(),
                countsByGroup,
                summaries,
                PRELIMINARY_MATCH_DISCLAIMER
        );
    }

    private BloodBank findBank(UUID bankId) {
        return bloodBanks.findById(bankId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "BLOOD_BANK_NOT_FOUND", "Blood bank was not found"));
    }

    private BloodRequest findBloodRequest(UUID reqId) {
        return bloodRequests.findById(reqId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "BLOOD_REQUEST_NOT_FOUND", "Blood request was not found"));
    }

    private String normalizeBloodGroup(String raw) {
        String normalized = raw == null ? "" : raw.trim().toUpperCase(Locale.ROOT).replace(" ", "");
        if (!VALID_BLOOD_GROUPS.contains(normalized)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_BLOOD_GROUP",
                    "Blood group must be one of: A+, A-, B+, B-, AB+, AB-, O+, O-");
        }
        return normalized;
    }

    private String normalizeUrgency(String raw) {
        if (raw == null || raw.isBlank()) {
            return "STANDARD";
        }
        String normalized = raw.trim().toUpperCase(Locale.ROOT);
        return VALID_URGENCIES.contains(normalized) ? normalized : "STANDARD";
    }

    private HealthcareDtos.BloodBankResponse toBankResponse(BloodBank b) {
        return new HealthcareDtos.BloodBankResponse(
                b.getId(), b.getName(), b.getAddress(), b.getLatitude(), b.getLongitude(),
                b.getPhone(), b.isVerified(), b.getOwnerUserId(), b.getVerificationStatus(),
                b.getCreatedAt(), b.getUpdatedAt()
        );
    }

    private HealthcareDtos.BloodInventoryResponse toInventoryResponse(BloodInventory inv, String bankName) {
        return new HealthcareDtos.BloodInventoryResponse(
                inv.getId(), inv.getBloodBankId(), inv.getBloodGroup(), inv.getUnitsAvailable(),
                inv.getUpdatedAt(), bankName
        );
    }

    private HealthcareDtos.BloodDonorProfileResponse toDonorProfileResponse(BloodDonorProfile p) {
        return new HealthcareDtos.BloodDonorProfileResponse(
                p.getUserId(), p.getReportedBloodGroup(), p.isAvailable(), p.getLastDonationDate(),
                p.getLatitude(), p.getLongitude(), p.isEligibilityDisclaimerAccepted(), p.getNotes(),
                p.getCreatedAt(), p.getUpdatedAt(), PRELIMINARY_DONOR_DISCLAIMER
        );
    }

    private HealthcareDtos.BloodRequestResponse enrichBloodRequest(BloodRequest req) {
        return enrichBloodRequests(List.of(req)).get(0);
    }

    private List<HealthcareDtos.BloodRequestResponse> enrichBloodRequests(List<BloodRequest> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, String> bankNames = bankNameMap(list.stream().map(BloodRequest::getBloodBankId).filter(Objects::nonNull).toList());
        Map<UUID, String> userNames = userNameMap(list.stream().map(BloodRequest::getRequesterId).filter(Objects::nonNull).toList());
        return list.stream().map(r -> new HealthcareDtos.BloodRequestResponse(
                r.getId(), r.getRequesterId(), r.getBloodBankId(), r.getIncidentId(),
                r.getBloodGroup(), r.getUnitsRequested(), r.getUrgency(), r.getStatus(),
                r.isInventoryDeducted(), r.getReviewedBy(), r.getReviewedAt(), r.getRejectionReason(),
                r.getCreatedAt(), r.getUpdatedAt(),
                r.getBloodBankId() != null ? bankNames.get(r.getBloodBankId()) : null,
                userNames.get(r.getRequesterId())
        )).toList();
    }

    private HealthcareDtos.BloodDonationOfferResponse enrichOffer(BloodDonationOffer offer) {
        return enrichOffers(List.of(offer)).get(0);
    }

    private List<HealthcareDtos.BloodDonationOfferResponse> enrichOffers(List<BloodDonationOffer> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, String> bankNames = bankNameMap(list.stream().map(BloodDonationOffer::getBloodBankId).filter(Objects::nonNull).toList());
        Map<UUID, String> donorNames = userNameMap(list.stream().map(BloodDonationOffer::getDonorUserId).filter(Objects::nonNull).toList());
        return list.stream().map(o -> new HealthcareDtos.BloodDonationOfferResponse(
                o.getId(), o.getDonorUserId(), o.getBloodBankId(), o.getBloodRequestId(),
                o.getReportedBloodGroup(), o.getUnitsOffered(), o.getStatus(), o.getAppointmentAt(),
                o.getStaffNotes(), o.getVerifiedBy(), o.getCreatedAt(), o.getUpdatedAt(),
                o.getBloodBankId() != null ? bankNames.get(o.getBloodBankId()) : null,
                donorNames.get(o.getDonorUserId())
        )).toList();
    }

    private Map<UUID, String> bankNameMap(Collection<UUID> ids) {
        if (ids == null || ids.isEmpty()) return Map.of();
        return bloodBanks.findAllById(ids.stream().distinct().toList()).stream()
                .collect(Collectors.toMap(BloodBank::getId, BloodBank::getName, (a, b) -> a));
    }

    private Map<UUID, String> userNameMap(Collection<UUID> ids) {
        if (users == null || ids == null || ids.isEmpty()) return Map.of();
        return users.findAllById(ids.stream().distinct().toList()).stream()
                .collect(Collectors.toMap(UserAccount::getId, UserAccount::getDisplayName, (a, b) -> a));
    }
}
