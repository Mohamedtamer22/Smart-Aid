package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.exception.ApiException;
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
public class MedicalDeliveryService {
    private static final Map<String, Set<String>> DELIVERY_TRANSITIONS = Map.of(
            "ASSIGNED", Set.of("PICKED_UP", "IN_TRANSIT", "DELIVERED", "FAILED", "CANCELLED"),
            "PICKED_UP", Set.of("IN_TRANSIT", "DELIVERED", "FAILED"),
            "IN_TRANSIT", Set.of("DELIVERED", "FAILED"),
            "DELIVERED", Set.of(),
            "FAILED", Set.of(),
            "CANCELLED", Set.of()
    );

    private final MedicalDeliveryRepository medicalDeliveries;
    private final MedicineOrderRepository medicineOrders;
    private final PharmacyRepository pharmacies;
    private final MedicineRepository medicines;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final HealthcareNotificationService notifications;

    @Autowired
    public MedicalDeliveryService(
            MedicalDeliveryRepository medicalDeliveries,
            MedicineOrderRepository medicineOrders,
            PharmacyRepository pharmacies,
            MedicineRepository medicines,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            HealthcareNotificationService notifications
    ) {
        this.medicalDeliveries = medicalDeliveries;
        this.medicineOrders = medicineOrders;
        this.pharmacies = pharmacies;
        this.medicines = medicines;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.notifications = notifications;
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicalDeliveryResponse> listDeliveries(Authentication auth) {
        if (orgGuard.isAdmin(auth)) {
            return enrichDeliveries(medicalDeliveries.findAllByOrderByCreatedAtDesc());
        }
        Set<UUID> ownedPharmacies = orgGuard.ownedPharmacyIds(orgGuard.userId(auth));
        if (ownedPharmacies.isEmpty()) {
            return List.of();
        }
        List<UUID> orderIds = medicineOrders.findByPharmacyIdInOrderByCreatedAtDesc(ownedPharmacies).stream()
                .map(MedicineOrder::getId)
                .toList();
        if (orderIds.isEmpty()) {
            return List.of();
        }
        return enrichDeliveries(medicalDeliveries.findByOrderIdInOrderByCreatedAtDesc(orderIds));
    }

    @Transactional
    public HealthcareDtos.MedicalDeliveryResponse createDelivery(
            Authentication auth,
            HealthcareDtos.CreateDeliveryRequest req
    ) {
        MedicineOrder order = medicineOrders.findById(req.orderId())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "ORDER_NOT_FOUND", "Medicine order was not found"));
        orgGuard.assertPharmacyOwner(auth, order.getPharmacyId());

        String code = "SA-DEL-" + UUID.randomUUID().toString().substring(0, 8).toUpperCase(Locale.ROOT);
        MedicalDelivery saved = medicalDeliveries.save(new MedicalDelivery(
                req.orderId(), code, req.courierName(), req.courierPhone(),
                req.etaMinutes(), req.pickupAddress(), req.deliveryAddress()
        ));
        audit.record(orgGuard.userId(auth), "MEDICAL_DELIVERY_CREATED", "MEDICAL_DELIVERY", saved.getId());
        return enrichDelivery(saved);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicalDeliveryResponse trackDelivery(Authentication auth, String trackingCode) {
        MedicalDelivery delivery = findByTrackingCode(trackingCode);
        MedicineOrder order = medicineOrders.findById(delivery.getOrderId()).orElse(null);
        orgGuard.assertDeliveryTrackAccess(auth, order);
        return enrichDelivery(delivery);
    }

    @Transactional
    public HealthcareDtos.MedicalDeliveryResponse updateDeliveryStatus(
            Authentication auth,
            String trackingCode,
            String status,
            Integer etaMinutes
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicalDelivery delivery = findByTrackingCode(trackingCode);
        MedicineOrder order = medicineOrders.findById(delivery.getOrderId()).orElse(null);
        if (order != null) {
            orgGuard.assertPharmacyOwner(auth, order.getPharmacyId());
        } else if (!orgGuard.isAdmin(auth)) {
            throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not own or manage this delivery");
        }

        boolean statusChanged = false;
        if (status != null && !status.isBlank()) {
            String nextStatus = status.trim().toUpperCase(Locale.ROOT);
            String currentStatus = delivery.getDeliveryStatus() != null
                    ? delivery.getDeliveryStatus().toUpperCase(Locale.ROOT)
                    : "ASSIGNED";
            if (!nextStatus.equals(currentStatus)) {
                Set<String> allowed = DELIVERY_TRANSITIONS.getOrDefault(currentStatus, Set.of());
                if (!allowed.contains(nextStatus)) {
                    throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                            "Cannot transition medical delivery from " + currentStatus + " to " + nextStatus);
                }
                delivery.setDeliveryStatus(nextStatus);
                statusChanged = true;
            }
        }
        if (etaMinutes != null && etaMinutes >= 0 && !"DELIVERED".equalsIgnoreCase(delivery.getDeliveryStatus())) {
            delivery.setEtaMinutes(etaMinutes);
        }

        MedicalDelivery saved = medicalDeliveries.save(delivery);
        audit.record(actorId, "MEDICAL_DELIVERY_UPDATED", "MEDICAL_DELIVERY", saved.getId(),
                Map.of("deliveryStatus", saved.getDeliveryStatus()));
        if (statusChanged && order != null && notifications != null) {
            notifications.notifyMedicineOrderUpdated(order, actorId, "DELIVERY_" + saved.getDeliveryStatus());
        }
        return enrichDelivery(saved);
    }

    private MedicalDelivery findByTrackingCode(String trackingCode) {
        return medicalDeliveries.findByTrackingCodeIgnoreCase(trackingCode.trim())
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "DELIVERY_NOT_FOUND", "Tracking code was not found"));
    }

    private HealthcareDtos.MedicalDeliveryResponse enrichDelivery(MedicalDelivery delivery) {
        return enrichDeliveries(List.of(delivery)).get(0);
    }

    private List<HealthcareDtos.MedicalDeliveryResponse> enrichDeliveries(List<MedicalDelivery> list) {
        if (list.isEmpty()) return List.of();
        List<UUID> orderIds = list.stream().map(MedicalDelivery::getOrderId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, MedicineOrder> orderMap = orderIds.isEmpty() ? Map.of() : medicineOrders.findAllById(orderIds).stream()
                .collect(Collectors.toMap(MedicineOrder::getId, Function.identity(), (a, b) -> a));

        Collection<UUID> phIds = orderMap.values().stream().map(MedicineOrder::getPharmacyId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, String> phNames = (pharmacies != null && !phIds.isEmpty())
                ? pharmacies.findAllById(phIds).stream().collect(Collectors.toMap(Pharmacy::getId, Pharmacy::getName, (a, b) -> a))
                : Map.of();

        Collection<UUID> medIds = orderMap.values().stream().map(MedicineOrder::getMedicineId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, String> medNames = (medicines != null && !medIds.isEmpty())
                ? medicines.findAllById(medIds).stream().collect(Collectors.toMap(Medicine::getId, Medicine::getName, (a, b) -> a))
                : Map.of();

        return list.stream().map(d -> {
            MedicineOrder order = orderMap.get(d.getOrderId());
            UUID phId = order != null ? order.getPharmacyId() : null;
            UUID medId = order != null ? order.getMedicineId() : null;
            return new HealthcareDtos.MedicalDeliveryResponse(
                    d.getId(), d.getOrderId(), d.getTrackingCode(), d.getCourierName(), d.getCourierPhone(),
                    d.getDeliveryStatus(), d.getEtaMinutes(), d.getPickupAddress(), d.getDeliveryAddress(),
                    d.getDeliveredAt(), d.getCreatedAt(), d.getUpdatedAt(),
                    phId,
                    phId != null ? phNames.get(phId) : null,
                    medId != null ? medNames.get(medId) : null
            );
        }).toList();
    }
}
