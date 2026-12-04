package com.smartaid.platform.healthcare;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface MedicineAssistanceRequestRepository extends JpaRepository<MedicineAssistanceRequest, UUID> {
    List<MedicineAssistanceRequest> findByBeneficiaryUserIdOrderByCreatedAtDesc(UUID beneficiaryUserId);

    List<MedicineAssistanceRequest> findByPharmacyIdOrderByCreatedAtDesc(UUID pharmacyId);

    List<MedicineAssistanceRequest> findByPharmacyIdAndStatusOrderByCreatedAtDesc(UUID pharmacyId, String status);

    List<MedicineAssistanceRequest> findByPharmacyIdInOrPharmacyIdIsNullOrderByCreatedAtDesc(Collection<UUID> pharmacyIds);

    List<MedicineAssistanceRequest> findByStatusOrderByCreatedAtDesc(String status);

    List<MedicineAssistanceRequest> findAllByOrderByCreatedAtDesc();
}
