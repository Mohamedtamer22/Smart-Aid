package com.smartaid.platform.healthcare;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface MedicineOrderRepository extends JpaRepository<MedicineOrder, UUID> {
    List<MedicineOrder> findByUserIdOrderByCreatedAtDesc(UUID userId);
    List<MedicineOrder> findByOrderStatusOrderByCreatedAtDesc(String orderStatus);
    List<MedicineOrder> findByOrderStatusInOrderByCreatedAtDesc(Collection<String> orderStatuses);
    List<MedicineOrder> findByPharmacyIdOrderByCreatedAtDesc(UUID pharmacyId);
    List<MedicineOrder> findByPharmacyIdAndOrderStatusOrderByCreatedAtDesc(UUID pharmacyId, String orderStatus);
    List<MedicineOrder> findByPharmacyIdInAndOrderStatusInOrderByCreatedAtDesc(Collection<UUID> pharmacyIds, Collection<String> orderStatuses);
    List<MedicineOrder> findByPharmacyIdInOrderByCreatedAtDesc(Collection<UUID> pharmacyIds);
}
