package com.smartaid.platform.healthcare;

import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface PharmacyInventoryRepository extends JpaRepository<PharmacyInventory, UUID> {
    List<PharmacyInventory> findByPharmacyId(UUID pharmacyId);
    Optional<PharmacyInventory> findByPharmacyIdAndMedicineId(UUID pharmacyId, UUID medicineId);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select pi from PharmacyInventory pi where pi.pharmacyId = :pharmacyId and pi.medicineId = :medicineId")
    Optional<PharmacyInventory> findByPharmacyIdAndMedicineIdForUpdate(
            @Param("pharmacyId") UUID pharmacyId,
            @Param("medicineId") UUID medicineId
    );

    List<PharmacyInventory> findByMedicineIdAndStockQuantityGreaterThan(UUID medicineId, int minStock);
}
