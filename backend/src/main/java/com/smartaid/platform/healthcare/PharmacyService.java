package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.exception.ExpiredMedicineDonationException;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Collection;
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
public class PharmacyService {
    public static final String DONATION_SAFETY_DISCLAIMER =
            "Medicine donations require physical inspection at a verified pharmacy. Never accept expired, opened, or peer-to-peer prescription medications.";

    private static final Map<String, Set<String>> ORDER_TRANSITIONS = Map.of(
            "PLACED", Set.of("CONFIRMED", "APPROVED", "DISPENSED", "DISPATCHED", "COMPLETED", "REJECTED", "CANCELLED"),
            "RX_PENDING", Set.of(),
            "CONFIRMED", Set.of("DISPENSED", "DISPATCHED", "COMPLETED", "CANCELLED"),
            "APPROVED", Set.of("DISPENSED", "DISPATCHED", "COMPLETED", "CANCELLED"),
            "DISPENSED", Set.of("DISPATCHED", "COMPLETED"),
            "DISPATCHED", Set.of("COMPLETED"),
            "COMPLETED", Set.of(),
            "REJECTED", Set.of(),
            "CANCELLED", Set.of()
    );

    private static final Map<String, Set<String>> DONATION_TRANSITIONS = Map.of(
            "SUBMITTED", Set.of("INSPECTION_SCHEDULED", "APPROVED_STOCKED", "REJECTED", "EXPIRED_BLOCKED"),
            "INSPECTION_SCHEDULED", Set.of("APPROVED_STOCKED", "REJECTED", "EXPIRED_BLOCKED"),
            "APPROVED_STOCKED", Set.of(),
            "ALLOCATED", Set.of(),
            "REJECTED", Set.of(),
            "EXPIRED_BLOCKED", Set.of()
    );

    private static final Map<String, Set<String>> ASSISTANCE_TRANSITIONS = Map.of(
            "PENDING", Set.of("UNDER_REVIEW", "ALLOCATED", "READY_FOR_PICKUP", "FULFILLED", "REJECTED", "CANCELLED"),
            "UNDER_REVIEW", Set.of("ALLOCATED", "READY_FOR_PICKUP", "FULFILLED", "REJECTED", "CANCELLED"),
            "ALLOCATED", Set.of("READY_FOR_PICKUP", "FULFILLED", "CANCELLED"),
            "READY_FOR_PICKUP", Set.of("FULFILLED", "CANCELLED"),
            "FULFILLED", Set.of(),
            "REJECTED", Set.of(),
            "CANCELLED", Set.of()
    );

    private final PharmacyRepository pharmacies;
    private final MedicineRepository medicines;
    private final PharmacyInventoryRepository pharmacyInventories;
    private final MedicineOrderRepository medicineOrders;
    private final MedicalDeliveryRepository medicalDeliveries;
    private final MedicineDonationRepository medicineDonations;
    private final MedicineAssistanceRequestRepository assistanceRequests;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final MedicineDonationExpiryHelper expiryHelper;
    private final HealthcareNotificationService notifications;

    @Autowired
    public PharmacyService(
            PharmacyRepository pharmacies,
            MedicineRepository medicines,
            PharmacyInventoryRepository pharmacyInventories,
            MedicineOrderRepository medicineOrders,
            MedicalDeliveryRepository medicalDeliveries,
            MedicineDonationRepository medicineDonations,
            MedicineAssistanceRequestRepository assistanceRequests,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            MedicineDonationExpiryHelper expiryHelper,
            HealthcareNotificationService notifications
    ) {
        this.pharmacies = pharmacies;
        this.medicines = medicines;
        this.pharmacyInventories = pharmacyInventories;
        this.medicineOrders = medicineOrders;
        this.medicalDeliveries = medicalDeliveries;
        this.medicineDonations = medicineDonations;
        this.assistanceRequests = assistanceRequests;
        this.users = users;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.expiryHelper = expiryHelper;
        this.notifications = notifications;
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.PharmacyResponse> listPharmacies(boolean emergencySuppliesOnly) {
        List<Pharmacy> list = emergencySuppliesOnly
                ? pharmacies.findByVerifiedTrueAndEmergencySuppliesAvailableTrueOrderByNameAsc()
                : pharmacies.findByVerifiedTrueOrderByNameAsc();
        return list.stream().map(this::toPharmacyResponse).toList();
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.PharmacyResponse getPharmacy(UUID id) {
        return toPharmacyResponse(findPharmacy(id));
    }

    @Transactional
    public HealthcareDtos.PharmacyResponse createPharmacy(Authentication auth, HealthcareDtos.CreatePharmacyRequest req) {
        UUID actorId = orgGuard.userId(auth);
        Pharmacy pharmacy = new Pharmacy(
                req.name().trim(),
                req.address().trim(),
                req.latitude(),
                req.longitude(),
                req.phone(),
                req.openingHours(),
                true,
                req.emergencySuppliesAvailable() == null || req.emergencySuppliesAvailable()
        );
        if (orgGuard.hasRole(auth, "PHARMACIST")) {
            pharmacy.setOwnerUserId(actorId);
        }
        pharmacy.setVerificationStatus("VERIFIED");
        pharmacy.setVerifiedBy(actorId);
        pharmacy.setVerifiedAt(Instant.now());
        Pharmacy saved = pharmacies.save(pharmacy);
        audit.record(actorId, "PHARMACY_CREATED", "PHARMACY", saved.getId());
        return toPharmacyResponse(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineResponse> searchMedicines(String query, boolean emergencySuppliesOnly) {
        List<Medicine> list;
        if (emergencySuppliesOnly) {
            List<Medicine> supplies = medicines.findByIsEmergencySupplyTrueOrderByNameAsc();
            if (query == null || query.isBlank()) {
                list = supplies;
            } else {
                String q = query.trim().toLowerCase(Locale.ROOT);
                list = supplies.stream()
                        .filter(m -> m.getName().toLowerCase(Locale.ROOT).contains(q)
                                || (m.getActiveIngredient() != null && m.getActiveIngredient().toLowerCase(Locale.ROOT).contains(q)))
                        .toList();
            }
        } else if (query == null || query.isBlank()) {
            list = medicines.findAll();
        } else {
            String trimmed = query.trim();
            list = medicines.findByNameContainingIgnoreCaseOrActiveIngredientContainingIgnoreCase(trimmed, trimmed);
        }
        return list.stream().map(this::toMedicineResponse).toList();
    }

    @Transactional
    public HealthcareDtos.MedicineResponse createMedicine(UUID actorId, HealthcareDtos.CreateMedicineRequest req) {
        Medicine med = new Medicine(
                req.name().trim(),
                req.activeIngredient() != null ? req.activeIngredient().trim() : null,
                req.dosageForm() != null ? req.dosageForm().trim() : null,
                Boolean.TRUE.equals(req.isEmergencySupply()),
                Boolean.TRUE.equals(req.prescriptionRequired())
        );
        if (req.strength() != null && !req.strength().isBlank()) med.setStrength(req.strength().trim());
        if (req.category() != null && !req.category().isBlank()) med.setCategory(req.category().trim().toUpperCase(Locale.ROOT));
        if (req.manufacturer() != null && !req.manufacturer().isBlank()) med.setManufacturer(req.manufacturer().trim());
        Medicine saved = medicines.save(med);
        audit.record(actorId, "MEDICINE_CREATED", "MEDICINE", saved.getId());
        return toMedicineResponse(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.PharmacyInventoryItemResponse> getPharmacyInventory(UUID pharmacyId) {
        findPharmacy(pharmacyId);
        List<PharmacyInventory> items = pharmacyInventories.findByPharmacyId(pharmacyId);
        Map<UUID, Medicine> medMap = medicines.findAllById(
                items.stream().map(PharmacyInventory::getMedicineId).toList()
        ).stream().collect(Collectors.toMap(Medicine::getId, Function.identity()));

        return items.stream().map(item -> {
            Medicine m = medMap.get(item.getMedicineId());
            return new HealthcareDtos.PharmacyInventoryItemResponse(
                    item.getId(),
                    item.getPharmacyId(),
                    item.getMedicineId(),
                    m != null ? m.getName() : "Unknown",
                    m != null ? m.getActiveIngredient() : null,
                    m != null ? m.getDosageForm() : null,
                    m != null && m.isEmergencySupply(),
                    m != null && m.isPrescriptionRequired(),
                    item.getStockQuantity(),
                    item.getUnitPrice(),
                    item.getUpdatedAt()
            );
        }).toList();
    }

    @Transactional
    public HealthcareDtos.PharmacyInventoryResponse updatePharmacyInventory(
            Authentication auth,
            UUID pharmacyId,
            UUID medicineId,
            HealthcareDtos.UpdateInventoryRequest req
    ) {
        orgGuard.assertPharmacyOwner(auth, pharmacyId);
        findPharmacy(pharmacyId);
        Medicine med = medicines.findById(medicineId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "MEDICINE_NOT_FOUND", "Medicine was not found"));
        PharmacyInventory inv = pharmacyInventories.findByPharmacyIdAndMedicineId(pharmacyId, medicineId)
                .orElseGet(() -> new PharmacyInventory(pharmacyId, medicineId, req.stockQuantity(),
                        req.unitPrice() != null ? req.unitPrice() : BigDecimal.ZERO));
        inv.setStockQuantity(req.stockQuantity());
        if (req.unitPrice() != null) {
            inv.setUnitPrice(req.unitPrice());
        }
        PharmacyInventory saved = pharmacyInventories.save(inv);
        audit.record(orgGuard.userId(auth), "PHARMACY_INVENTORY_UPDATED", "PHARMACY_INVENTORY", saved.getId());
        return new HealthcareDtos.PharmacyInventoryResponse(
                saved.getId(), saved.getPharmacyId(), saved.getMedicineId(), med.getName(),
                saved.getStockQuantity(), saved.getUnitPrice(), saved.getUpdatedAt()
        );
    }

    @Transactional
    public HealthcareDtos.MedicineOrderResponse placeMedicineOrder(UUID userId, HealthcareDtos.CreateMedicineOrderRequest req) {
        Pharmacy pharmacy = findPharmacy(req.pharmacyId());
        Medicine med = medicines.findById(req.medicineId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "MEDICINE_NOT_FOUND", "Medicine was not found"));

        boolean delivery = Boolean.TRUE.equals(req.deliveryRequested());
        String rxRef = req.prescriptionReference() != null && !req.prescriptionReference().isBlank()
                ? req.prescriptionReference().trim()
                : null;

        if (med.isPrescriptionRequired()) {
            if (rxRef == null) {
                throw new ApiException(HttpStatus.FORBIDDEN, "PRESCRIPTION_REQUIRED",
                        "Prescription-only medications cannot be ordered without a valid prescription reference and pharmacist verification");
            }
            PharmacyInventory inv = pharmacyInventories.findByPharmacyIdAndMedicineIdForUpdate(req.pharmacyId(), req.medicineId())
                    .or(() -> pharmacyInventories.findByPharmacyIdAndMedicineId(req.pharmacyId(), req.medicineId()))
                    .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, "OUT_OF_STOCK", "Item is not stocked at this pharmacy"));
            if (inv.getStockQuantity() < req.quantity()) {
                throw new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                        "Requested quantity exceeds currently verified stock (" + inv.getStockQuantity() + ")");
            }
            MedicineOrder rxOrder = new MedicineOrder(
                    userId, req.pharmacyId(), req.medicineId(), req.quantity(), delivery, req.deliveryAddress()
            );
            rxOrder.setPrescriptionReference(rxRef);
            rxOrder.setPrescriptionVerified(false);
            rxOrder.setOrderStatus("RX_PENDING");
            if (inv.getUnitPrice() != null) {
                rxOrder.setTotalPrice(inv.getUnitPrice().multiply(BigDecimal.valueOf(req.quantity())));
            }
            MedicineOrder saved = medicineOrders.save(rxOrder);
            audit.record(userId, "MEDICINE_ORDER_PLACED", "MEDICINE_ORDER", saved.getId(),
                    Map.of("orderStatus", "RX_PENDING", "prescriptionRequired", true));
            if (notifications != null) {
                notifications.notifyMedicineOrderCreated(saved, userId);
            }
            return enrichOrder(saved, pharmacy, med);
        }

        PharmacyInventory inv = pharmacyInventories.findByPharmacyIdAndMedicineIdForUpdate(req.pharmacyId(), req.medicineId())
                .or(() -> pharmacyInventories.findByPharmacyIdAndMedicineId(req.pharmacyId(), req.medicineId()))
                .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, "OUT_OF_STOCK", "Item is not stocked at this pharmacy"));
        if (inv.getStockQuantity() < req.quantity()) {
            throw new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                    "Requested quantity exceeds currently verified stock (" + inv.getStockQuantity() + ")");
        }
        inv.setStockQuantity(inv.getStockQuantity() - req.quantity());
        pharmacyInventories.save(inv);

        MedicineOrder order = new MedicineOrder(
                userId, req.pharmacyId(), req.medicineId(), req.quantity(), delivery, req.deliveryAddress()
        );
        if (inv.getUnitPrice() != null) {
            order.setTotalPrice(inv.getUnitPrice().multiply(BigDecimal.valueOf(req.quantity())));
        }
        MedicineOrder saved = medicineOrders.save(order);
        String trackingCode = null;
        if (delivery) {
            trackingCode = createAutoDelivery(saved, pharmacy).getTrackingCode();
        }
        audit.record(userId, "MEDICINE_ORDER_PLACED", "MEDICINE_ORDER", saved.getId());
        if (notifications != null) {
            notifications.notifyMedicineOrderCreated(saved, userId);
        }
        return enrichOrder(saved, pharmacy, med, trackingCode);
    }

    @Transactional
    public HealthcareDtos.MedicineOrderResponse verifyPrescription(
            Authentication auth,
            UUID orderId,
            HealthcareDtos.VerifyPrescriptionRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicineOrder order = findOrder(orderId);
        orgGuard.assertPharmacyOwner(auth, order.getPharmacyId());

        if (!"RX_PENDING".equalsIgnoreCase(order.getOrderStatus())) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Only RX_PENDING orders can undergo prescription verification");
        }

        boolean approved = Boolean.TRUE.equals(req.approved());
        Instant now = Instant.now();
        order.setPrescriptionVerified(approved);
        order.setPrescriptionVerifiedBy(actorId);
        order.setPrescriptionVerifiedAt(now);

        if (approved) {
            PharmacyInventory inv = pharmacyInventories
                    .findByPharmacyIdAndMedicineIdForUpdate(order.getPharmacyId(), order.getMedicineId())
                    .or(() -> pharmacyInventories.findByPharmacyIdAndMedicineId(order.getPharmacyId(), order.getMedicineId()))
                    .orElseThrow(() -> new ApiException(HttpStatus.CONFLICT, "OUT_OF_STOCK", "Item is not stocked at this pharmacy"));
            if (inv.getStockQuantity() < order.getQuantity()) {
                throw new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                        "Requested quantity exceeds currently verified stock (" + inv.getStockQuantity() + ")");
            }
            inv.setStockQuantity(inv.getStockQuantity() - order.getQuantity());
            pharmacyInventories.save(inv);
            if (order.getTotalPrice() == null && inv.getUnitPrice() != null) {
                order.setTotalPrice(inv.getUnitPrice().multiply(BigDecimal.valueOf(order.getQuantity())));
            }
            order.setOrderStatus("APPROVED");
            if (order.isDeliveryRequested() && medicalDeliveries.findByOrderId(order.getId()).isEmpty()) {
                createAutoDelivery(order, findPharmacy(order.getPharmacyId()));
            }
        } else {
            order.setOrderStatus("REJECTED");
            if (req.reason() != null && !req.reason().isBlank()) {
                order.setRejectionReason(req.reason().trim());
            }
        }

        MedicineOrder saved = medicineOrders.save(order);
        audit.record(actorId, "MEDICINE_ORDER_RX_VERIFIED", "MEDICINE_ORDER", saved.getId(),
                Map.of("approved", approved, "status", saved.getOrderStatus()));
        if (notifications != null) {
            notifications.notifyMedicineOrderUpdated(saved, actorId, saved.getOrderStatus());
        }
        return enrichOrder(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineOrderResponse> myMedicineOrders(UUID userId) {
        return enrichOrders(medicineOrders.findByUserIdOrderByCreatedAtDesc(userId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineOrderResponse> pendingMedicineOrders(Authentication auth) {
        List<String> pendingStatuses = List.of("PLACED", "RX_PENDING");
        if (orgGuard.isAdmin(auth)) {
            return enrichOrders(medicineOrders.findByOrderStatusInOrderByCreatedAtDesc(pendingStatuses));
        }
        Set<UUID> owned = orgGuard.ownedPharmacyIds(orgGuard.userId(auth));
        if (owned.isEmpty()) {
            return List.of();
        }
        return enrichOrders(medicineOrders.findByPharmacyIdInAndOrderStatusInOrderByCreatedAtDesc(owned, pendingStatuses));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineOrderResponse> listPharmacyOrders(
            Authentication auth,
            UUID pharmacyId,
            String status
    ) {
        orgGuard.assertPharmacyOwner(auth, pharmacyId);
        findPharmacy(pharmacyId);
        List<MedicineOrder> list = (status != null && !status.isBlank())
                ? medicineOrders.findByPharmacyIdAndOrderStatusOrderByCreatedAtDesc(pharmacyId, status.trim().toUpperCase(Locale.ROOT))
                : medicineOrders.findByPharmacyIdOrderByCreatedAtDesc(pharmacyId);
        return enrichOrders(list);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicineOrderResponse getMedicineOrder(Authentication auth, UUID orderId) {
        UUID actorId = orgGuard.userId(auth);
        MedicineOrder order = findOrder(orderId);
        if (!order.getUserId().equals(actorId)) {
            orgGuard.assertPharmacyOwner(auth, order.getPharmacyId());
        }
        return enrichOrder(order);
    }

    @Transactional
    public HealthcareDtos.MedicineOrderResponse updateMedicineOrderStatus(
            Authentication auth,
            UUID orderId,
            HealthcareDtos.UpdateStatusRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicineOrder order = findOrder(orderId);
        orgGuard.assertPharmacyOwner(auth, order.getPharmacyId());

        String currentStatus = order.getOrderStatus() != null ? order.getOrderStatus().toUpperCase(Locale.ROOT) : "PLACED";
        String nextStatus = req.status().trim().toUpperCase(Locale.ROOT);
        if ("RX_PENDING".equals(currentStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "RX_PENDING orders must be approved or rejected through /verify-prescription");
        }
        Set<String> allowed = ORDER_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition medicine order from " + currentStatus + " to " + nextStatus);
        }

        order.setOrderStatus(nextStatus);
        if ("REJECTED".equals(nextStatus) && req.note() != null && !req.note().isBlank()) {
            order.setRejectionReason(req.note().trim());
        }
        MedicineOrder saved = medicineOrders.save(order);
        audit.record(actorId, "MEDICINE_ORDER_STATUS_UPDATED", "MEDICINE_ORDER", saved.getId(),
                Map.of("status", nextStatus));
        if (notifications != null) {
            notifications.notifyMedicineOrderUpdated(saved, actorId, nextStatus);
        }
        return enrichOrder(saved);
    }

    // ==================== PHASE 7: SAFE MEDICINE DONATIONS & ASSISTANCE ====================

    @Transactional
    public HealthcareDtos.MedicineDonationResponse submitMedicineDonation(
            UUID donorId,
            HealthcareDtos.CreateMedicineDonationRequest req
    ) {
        if (!req.sealedPackagingConfirmed()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "SEALED_PACKAGING_REQUIRED",
                    "Only sealed, unopened medicine packaging may be submitted to a verified pharmacy");
        }
        if (req.expiryDate() == null || !req.expiryDate().isAfter(LocalDate.now())) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "DONATION_EXPIRED",
                    "Expired or same-day expiring medicines cannot be donated");
        }
        Pharmacy pharmacy = findPharmacy(req.pharmacyId());
        if (!pharmacy.isVerified()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "PHARMACY_NOT_VERIFIED",
                    "Medicine donations may only be routed to a verified pharmacy");
        }

        MedicineDonation donation = new MedicineDonation(
                donorId,
                req.pharmacyId(),
                req.medicineId(),
                req.medicineName().trim(),
                req.activeIngredient() != null ? req.activeIngredient().trim() : null,
                req.dosageForm() != null ? req.dosageForm().trim() : null,
                req.strength() != null ? req.strength().trim() : null,
                req.quantity(),
                req.batchNumber() != null ? req.batchNumber().trim() : null,
                req.expiryDate(),
                true,
                req.isPrescriptionMedicine()
        );
        MedicineDonation saved = medicineDonations.save(donation);
        audit.record(donorId, "MEDICINE_DONATION_OFFERED", "MEDICINE_DONATION", saved.getId());
        if (notifications != null) {
            notifications.notifyMedicineDonationOffered(saved, donorId);
        }
        return enrichDonation(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineDonationResponse> myMedicineDonations(UUID donorId) {
        return enrichDonations(medicineDonations.findByDonorUserIdOrderByCreatedAtDesc(donorId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineDonationResponse> listMedicineDonations(
            Authentication auth,
            UUID pharmacyId,
            String status
    ) {
        String normalizedStatus = status != null && !status.isBlank() ? status.trim().toUpperCase(Locale.ROOT) : null;
        if (pharmacyId != null) {
            orgGuard.assertPharmacyOwner(auth, pharmacyId);
            List<MedicineDonation> list = normalizedStatus != null
                    ? medicineDonations.findByPharmacyIdAndStatusOrderByCreatedAtDesc(pharmacyId, normalizedStatus)
                    : medicineDonations.findByPharmacyIdOrderByCreatedAtDesc(pharmacyId);
            return enrichDonations(list);
        }
        if (orgGuard.isAdmin(auth)) {
            List<MedicineDonation> list = normalizedStatus != null
                    ? medicineDonations.findByStatusOrderByCreatedAtDesc(normalizedStatus)
                    : medicineDonations.findAllByOrderByCreatedAtDesc();
            return enrichDonations(list);
        }
        Set<UUID> owned = orgGuard.ownedPharmacyIds(orgGuard.userId(auth));
        if (owned.isEmpty()) {
            return List.of();
        }
        List<MedicineDonation> list = normalizedStatus != null
                ? medicineDonations.findByPharmacyIdInAndStatusOrderByCreatedAtDesc(owned, normalizedStatus)
                : medicineDonations.findByPharmacyIdInOrderByCreatedAtDesc(owned);
        return enrichDonations(list);
    }

    @Transactional(noRollbackFor = ExpiredMedicineDonationException.class)
    public HealthcareDtos.MedicineDonationResponse reviewMedicineDonation(
            Authentication auth,
            UUID donationId,
            HealthcareDtos.ReviewMedicineDonationRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicineDonation donation = medicineDonations.findByIdForUpdate(donationId)
                .or(() -> medicineDonations.findById(donationId))
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "DONATION_NOT_FOUND", "Medicine donation was not found"));
        orgGuard.assertPharmacyOwner(auth, donation.getPharmacyId());

        String current = donation.getStatus() != null ? donation.getStatus().toUpperCase(Locale.ROOT) : "SUBMITTED";
        String next = req.status().trim().toUpperCase(Locale.ROOT);
        Set<String> allowed = DONATION_TRANSITIONS.getOrDefault(current, Set.of());
        if (!allowed.contains(next)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition medicine donation from " + current + " to " + next);
        }

        if (!donation.getExpiryDate().isAfter(LocalDate.now())
                && ("APPROVED_STOCKED".equals(next) || "INSPECTION_SCHEDULED".equals(next))) {
            if (expiryHelper != null) {
                expiryHelper.markExpiredBlocked(donation.getId(), actorId, "Blocked during pharmacy review: lot expired");
            }
            throw new ExpiredMedicineDonationException(
                    "Medicine donation lot is expired and has been marked EXPIRED_BLOCKED");
        }

        donation.setStatus(next);
        donation.setReviewedBy(actorId);
        donation.setReviewedAt(Instant.now());
        if (req.rejectionReason() != null && !req.rejectionReason().isBlank()) {
            donation.setRejectionReason(req.rejectionReason().trim());
        }
        MedicineDonation saved = medicineDonations.save(donation);
        audit.record(actorId, "MEDICINE_DONATION_REVIEWED", "MEDICINE_DONATION", saved.getId(),
                Map.of("status", next));
        if (notifications != null) {
            notifications.notifyMedicineDonationReviewed(saved, actorId);
        }
        return enrichDonation(saved);
    }

    @Transactional
    public HealthcareDtos.MedicineAssistanceResponse createAssistanceRequest(
            UUID beneficiaryId,
            HealthcareDtos.CreateMedicineAssistanceRequest req
    ) {
        if (req.pharmacyId() != null) {
            Pharmacy pharmacy = findPharmacy(req.pharmacyId());
            if (!pharmacy.isVerified()) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "PHARMACY_NOT_VERIFIED", "Target pharmacy is not verified");
            }
        }
        MedicineAssistanceRequest entity = new MedicineAssistanceRequest(
                beneficiaryId,
                req.pharmacyId(),
                req.medicineId(),
                req.requestedMedicineName().trim(),
                req.quantityRequested(),
                req.prescriptionReference() != null && !req.prescriptionReference().isBlank()
                        ? req.prescriptionReference().trim() : null,
                req.justificationNotes() != null && !req.justificationNotes().isBlank()
                        ? req.justificationNotes().trim() : null
        );
        MedicineAssistanceRequest saved = assistanceRequests.save(entity);
        audit.record(beneficiaryId, "MEDICINE_ASSISTANCE_CREATED", "MEDICINE_ASSISTANCE_REQUEST", saved.getId());
        return enrichAssistance(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineAssistanceResponse> myAssistanceRequests(UUID beneficiaryId) {
        return enrichAssistanceList(assistanceRequests.findByBeneficiaryUserIdOrderByCreatedAtDesc(beneficiaryId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicineAssistanceResponse> listAssistanceRequests(Authentication auth, String status) {
        String normalizedStatus = status != null && !status.isBlank() ? status.trim().toUpperCase(Locale.ROOT) : null;
        if (orgGuard.isAdmin(auth)) {
            List<MedicineAssistanceRequest> list = normalizedStatus != null
                    ? assistanceRequests.findByStatusOrderByCreatedAtDesc(normalizedStatus)
                    : assistanceRequests.findAllByOrderByCreatedAtDesc();
            return enrichAssistanceList(list);
        }
        Set<UUID> owned = orgGuard.ownedPharmacyIds(orgGuard.userId(auth));
        if (owned.isEmpty()) {
            return List.of();
        }
        List<MedicineAssistanceRequest> list = assistanceRequests
                .findByPharmacyIdInOrPharmacyIdIsNullOrderByCreatedAtDesc(owned).stream()
                .filter(r -> normalizedStatus == null || normalizedStatus.equalsIgnoreCase(r.getStatus()))
                .toList();
        return enrichAssistanceList(list);
    }

    @Transactional(noRollbackFor = ExpiredMedicineDonationException.class)
    public HealthcareDtos.MedicineAssistanceResponse allocateAssistanceRequest(
            Authentication auth,
            UUID requestId,
            HealthcareDtos.AllocateAssistanceRequest body
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicineAssistanceRequest req = assistanceRequests.findById(requestId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "ASSISTANCE_REQUEST_NOT_FOUND",
                        "Medicine assistance request was not found"));

        String currentStatus = req.getStatus() != null ? req.getStatus().toUpperCase(Locale.ROOT) : "PENDING";
        String nextStatus = body.status().trim().toUpperCase(Locale.ROOT);
        Set<String> allowed = ASSISTANCE_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition assistance request from " + currentStatus + " to " + nextStatus);
        }

        if ("REJECTED".equals(nextStatus) || "CANCELLED".equals(nextStatus)) {
            if (req.getPharmacyId() != null) {
                orgGuard.assertPharmacyOwner(auth, req.getPharmacyId());
            } else if (!orgGuard.isAdmin(auth) && orgGuard.ownedPharmacyIds(actorId).isEmpty()) {
                throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "Pharmacist authorization required");
            }
            req.setStatus(nextStatus);
            req.setReviewedBy(actorId);
            if (body.reviewNotes() != null && !body.reviewNotes().isBlank()) {
                req.setReviewNotes(body.reviewNotes().trim());
            }
            MedicineAssistanceRequest saved = assistanceRequests.save(req);
            audit.record(actorId, "MEDICINE_ASSISTANCE_UPDATED", "MEDICINE_ASSISTANCE_REQUEST", saved.getId(),
                    Map.of("status", nextStatus));
            if (notifications != null) {
                notifications.notifyMedicineAssistanceUpdated(saved, null, actorId);
            }
            return enrichAssistance(saved);
        }

        // Advancing an already-allocated request to READY_FOR_PICKUP / FULFILLED
        if (req.getAllocatedDonationId() != null
                && ("ALLOCATED".equals(currentStatus) || "READY_FOR_PICKUP".equals(currentStatus))) {
            if (req.getPharmacyId() != null) {
                orgGuard.assertPharmacyOwner(auth, req.getPharmacyId());
            }
            req.setStatus(nextStatus);
            req.setReviewedBy(actorId);
            if (body.reviewNotes() != null && !body.reviewNotes().isBlank()) {
                req.setReviewNotes(body.reviewNotes().trim());
            }
            MedicineAssistanceRequest saved = assistanceRequests.save(req);
            MedicineDonation linkedDonation = medicineDonations.findById(req.getAllocatedDonationId()).orElse(null);
            audit.record(actorId, "MEDICINE_ASSISTANCE_UPDATED", "MEDICINE_ASSISTANCE_REQUEST", saved.getId(),
                    Map.of("status", nextStatus));
            if (notifications != null) {
                notifications.notifyMedicineAssistanceUpdated(saved, linkedDonation, actorId);
            }
            return enrichAssistance(saved);
        }

        if (body.donationId() == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "DONATION_ID_REQUIRED",
                    "donationId is required to allocate donated stock");
        }

        MedicineDonation donation = medicineDonations.findByIdForUpdate(body.donationId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "DONATION_NOT_FOUND",
                        "Medicine donation lot was not found"));

        orgGuard.assertPharmacyOwner(auth, donation.getPharmacyId());
        if (req.getPharmacyId() != null && !req.getPharmacyId().equals(donation.getPharmacyId())) {
            throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                    "Assistance request targets a different pharmacy than the selected donation lot");
        }

        if (!donation.getExpiryDate().isAfter(LocalDate.now())) {
            if (expiryHelper != null) {
                expiryHelper.markExpiredBlocked(donation.getId(), actorId, "Blocked on allocation: lot expired");
            }
            throw new ExpiredMedicineDonationException(
                    "Cannot allocate expired medicine donation lot");
        }

        if (!"APPROVED_STOCKED".equalsIgnoreCase(donation.getStatus())) {
            throw new ApiException(HttpStatus.CONFLICT, "DONATION_NOT_AVAILABLE",
                    "Donation lot must be APPROVED_STOCKED before allocation (current: " + donation.getStatus() + ")");
        }

        boolean requiresRx = donation.isPrescriptionMedicine();
        if (!requiresRx && donation.getMedicineId() != null) {
            requiresRx = medicines.findById(donation.getMedicineId()).map(Medicine::isPrescriptionRequired).orElse(false);
        }
        if (requiresRx && (req.getPrescriptionReference() == null || req.getPrescriptionReference().isBlank())) {
            throw new ApiException(HttpStatus.FORBIDDEN, "PRESCRIPTION_REQUIRED",
                    "Prescription reference is required to allocate prescription-only donated medicine");
        }

        if (donation.getRemainingQuantity() < req.getQuantityRequested()) {
            throw new ApiException(HttpStatus.CONFLICT, "INSUFFICIENT_STOCK",
                    "Requested assistance quantity (" + req.getQuantityRequested()
                            + ") exceeds remaining donated lot quantity (" + donation.getRemainingQuantity() + ")");
        }

        donation.setAllocatedQuantity(donation.getAllocatedQuantity() + req.getQuantityRequested());
        if (donation.getRemainingQuantity() == 0) {
            donation.setStatus("ALLOCATED");
        }
        MedicineDonation savedDonation = medicineDonations.save(donation);

        req.setPharmacyId(donation.getPharmacyId());
        req.setAllocatedDonationId(donation.getId());
        req.setStatus(nextStatus);
        req.setReviewedBy(actorId);
        if (body.reviewNotes() != null && !body.reviewNotes().isBlank()) {
            req.setReviewNotes(body.reviewNotes().trim());
        }
        MedicineAssistanceRequest savedReq = assistanceRequests.save(req);

        audit.record(actorId, "MEDICINE_ASSISTANCE_ALLOCATED", "MEDICINE_ASSISTANCE_REQUEST", savedReq.getId(),
                Map.of("donationId", savedDonation.getId().toString(), "status", nextStatus));
        if (notifications != null) {
            notifications.notifyMedicineAssistanceUpdated(savedReq, savedDonation, actorId);
        }
        return enrichAssistance(savedReq);
    }

    private MedicalDelivery createAutoDelivery(MedicineOrder saved, Pharmacy pharmacy) {
        String trackingCode = "SA-DEL-" + saved.getId().toString().substring(0, 8).toUpperCase(Locale.ROOT);
        return medicalDeliveries.save(new MedicalDelivery(
                saved.getId(), trackingCode, "Smart Aid Sandbox Courier", "+20-100-000-0100",
                25, pharmacy.getAddress(),
                saved.getDeliveryAddress() != null ? saved.getDeliveryAddress() : "Patient Address"
        ));
    }

    private Pharmacy findPharmacy(UUID id) {
        return pharmacies.findById(id)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PHARMACY_NOT_FOUND", "Pharmacy was not found"));
    }

    private MedicineOrder findOrder(UUID id) {
        return medicineOrders.findById(id)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "ORDER_NOT_FOUND", "Order was not found"));
    }

    private HealthcareDtos.PharmacyResponse toPharmacyResponse(Pharmacy p) {
        return new HealthcareDtos.PharmacyResponse(
                p.getId(), p.getName(), p.getAddress(), p.getLatitude(), p.getLongitude(),
                p.getPhone(), p.getOpeningHours(), p.isVerified(), p.isEmergencySuppliesAvailable(),
                p.getOwnerUserId(), p.getVerificationStatus(), p.getCreatedAt(), p.getUpdatedAt()
        );
    }

    private HealthcareDtos.MedicineResponse toMedicineResponse(Medicine m) {
        return new HealthcareDtos.MedicineResponse(
                m.getId(), m.getName(), m.getActiveIngredient(), m.getDosageForm(),
                m.getStrength(), m.getCategory(), m.getManufacturer(),
                m.isEmergencySupply(), m.isPrescriptionRequired(), m.getCreatedAt()
        );
    }

    private HealthcareDtos.MedicineOrderResponse enrichOrder(MedicineOrder order) {
        return enrichOrders(List.of(order)).get(0);
    }

    private HealthcareDtos.MedicineOrderResponse enrichOrder(MedicineOrder o, Pharmacy ph, Medicine med) {
        return enrichOrder(o, ph, med, null);
    }

    private HealthcareDtos.MedicineOrderResponse enrichOrder(MedicineOrder o, Pharmacy ph, Medicine med, String trackingCode) {
        String patientName = null;
        if (users != null && o.getUserId() != null) {
            patientName = users.findById(o.getUserId()).map(UserAccount::getDisplayName).orElse(null);
        }
        String resolvedTracking = trackingCode != null ? trackingCode
                : medicalDeliveries.findByOrderId(o.getId()).map(MedicalDelivery::getTrackingCode).orElse(null);
        return new HealthcareDtos.MedicineOrderResponse(
                o.getId(), o.getUserId(), o.getPharmacyId(), o.getMedicineId(),
                o.getQuantity(), o.getOrderStatus(), o.isDeliveryRequested(), o.getDeliveryAddress(),
                o.getPrescriptionReference(), o.isPrescriptionVerified(), o.getPrescriptionVerifiedBy(),
                o.getPrescriptionVerifiedAt(), o.getRejectionReason(), o.getTotalPrice(),
                o.getCreatedAt(), o.getUpdatedAt(),
                med != null ? med.getName() : null,
                ph != null ? ph.getName() : null,
                patientName,
                med != null && med.isPrescriptionRequired(),
                resolvedTracking
        );
    }

    private List<HealthcareDtos.MedicineOrderResponse> enrichOrders(List<MedicineOrder> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, Pharmacy> pharmacyMap = pharmacies.findAllById(
                list.stream().map(MedicineOrder::getPharmacyId).distinct().toList()
        ).stream().collect(Collectors.toMap(Pharmacy::getId, Function.identity(), (a, b) -> a));
        Map<UUID, Medicine> medMap = medicines.findAllById(
                list.stream().map(MedicineOrder::getMedicineId).distinct().toList()
        ).stream().collect(Collectors.toMap(Medicine::getId, Function.identity(), (a, b) -> a));
        Map<UUID, String> userNames = userNameMap(list.stream().map(MedicineOrder::getUserId).toList());
        Map<UUID, String> trackingByOrder = medicalDeliveries
                .findByOrderIdInOrderByCreatedAtDesc(list.stream().map(MedicineOrder::getId).toList())
                .stream()
                .collect(Collectors.toMap(MedicalDelivery::getOrderId, MedicalDelivery::getTrackingCode, (a, b) -> a));

        return list.stream().map(o -> {
            Pharmacy ph = pharmacyMap.get(o.getPharmacyId());
            Medicine med = medMap.get(o.getMedicineId());
            return new HealthcareDtos.MedicineOrderResponse(
                    o.getId(), o.getUserId(), o.getPharmacyId(), o.getMedicineId(),
                    o.getQuantity(), o.getOrderStatus(), o.isDeliveryRequested(), o.getDeliveryAddress(),
                    o.getPrescriptionReference(), o.isPrescriptionVerified(), o.getPrescriptionVerifiedBy(),
                    o.getPrescriptionVerifiedAt(), o.getRejectionReason(), o.getTotalPrice(),
                    o.getCreatedAt(), o.getUpdatedAt(),
                    med != null ? med.getName() : null,
                    ph != null ? ph.getName() : null,
                    userNames.get(o.getUserId()),
                    med != null && med.isPrescriptionRequired(),
                    trackingByOrder.get(o.getId())
            );
        }).toList();
    }

    private HealthcareDtos.MedicineDonationResponse enrichDonation(MedicineDonation d) {
        return enrichDonations(List.of(d)).get(0);
    }

    private List<HealthcareDtos.MedicineDonationResponse> enrichDonations(List<MedicineDonation> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, String> phNames = pharmacies.findAllById(
                list.stream().map(MedicineDonation::getPharmacyId).distinct().toList()
        ).stream().collect(Collectors.toMap(Pharmacy::getId, Pharmacy::getName, (a, b) -> a));
        Map<UUID, String> donorNames = userNameMap(list.stream().map(MedicineDonation::getDonorUserId).toList());

        return list.stream().map(d -> new HealthcareDtos.MedicineDonationResponse(
                d.getId(), d.getDonorUserId(), d.getPharmacyId(), d.getMedicineId(),
                d.getMedicineName(), d.getActiveIngredient(), d.getDosageForm(), d.getStrength(),
                d.getQuantity(), d.getAllocatedQuantity(), d.getRemainingQuantity(), d.getBatchNumber(),
                d.getExpiryDate(), d.isSealedPackagingConfirmed(), d.isPrescriptionMedicine(),
                d.getStatus(), d.getRejectionReason(), d.getReviewedBy(), d.getReviewedAt(),
                d.getCreatedAt(), d.getUpdatedAt(),
                phNames.get(d.getPharmacyId()),
                donorNames.get(d.getDonorUserId()),
                DONATION_SAFETY_DISCLAIMER
        )).toList();
    }

    private HealthcareDtos.MedicineAssistanceResponse enrichAssistance(MedicineAssistanceRequest r) {
        return enrichAssistanceList(List.of(r)).get(0);
    }

    private List<HealthcareDtos.MedicineAssistanceResponse> enrichAssistanceList(List<MedicineAssistanceRequest> list) {
        if (list.isEmpty()) return List.of();
        List<UUID> phIds = list.stream().map(MedicineAssistanceRequest::getPharmacyId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, String> phNames = phIds.isEmpty() ? Map.of() : pharmacies.findAllById(phIds).stream()
                .collect(Collectors.toMap(Pharmacy::getId, Pharmacy::getName, (a, b) -> a));
        Map<UUID, String> benNames = userNameMap(list.stream().map(MedicineAssistanceRequest::getBeneficiaryUserId).toList());

        return list.stream().map(r -> new HealthcareDtos.MedicineAssistanceResponse(
                r.getId(), r.getBeneficiaryUserId(), r.getPharmacyId(), r.getMedicineId(),
                r.getRequestedMedicineName(), r.getQuantityRequested(), r.getPrescriptionReference(),
                r.getJustificationNotes(), r.getStatus(), r.getAllocatedDonationId(),
                r.getReviewedBy(), r.getReviewNotes(), r.getCreatedAt(), r.getUpdatedAt(),
                r.getPharmacyId() != null ? phNames.get(r.getPharmacyId()) : null,
                benNames.get(r.getBeneficiaryUserId())
        )).toList();
    }

    private Map<UUID, String> userNameMap(Collection<UUID> ids) {
        if (users == null || ids == null || ids.isEmpty()) return Map.of();
        return users.findAllById(ids.stream().filter(Objects::nonNull).distinct().toList()).stream()
                .collect(Collectors.toMap(UserAccount::getId, UserAccount::getDisplayName, (a, b) -> a));
    }
}
