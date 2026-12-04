package com.smartaid.platform.healthcare;

import jakarta.persistence.LockModeType;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface BloodInventoryRepository extends JpaRepository<BloodInventory, UUID> {
    List<BloodInventory> findByBloodBankIdOrderByBloodGroupAsc(UUID bloodBankId);
    List<BloodInventory> findByBloodBankIdInOrderByBloodGroupAsc(Collection<UUID> bloodBankIds);
    Optional<BloodInventory> findByBloodBankIdAndBloodGroupIgnoreCase(UUID bloodBankId, String bloodGroup);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select bi from BloodInventory bi where bi.bloodBankId = :bloodBankId and upper(bi.bloodGroup) = upper(:bloodGroup)")
    Optional<BloodInventory> findByBloodBankIdAndBloodGroupIgnoreCaseForUpdate(
            @Param("bloodBankId") UUID bloodBankId,
            @Param("bloodGroup") String bloodGroup
    );

    List<BloodInventory> findByBloodGroupIgnoreCaseAndUnitsAvailableGreaterThan(String bloodGroup, int minUnits);
}
