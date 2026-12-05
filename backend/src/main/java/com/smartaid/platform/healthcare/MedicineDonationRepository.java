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

public interface MedicineDonationRepository extends JpaRepository<MedicineDonation, UUID> {
    List<MedicineDonation> findByDonorUserIdOrderByCreatedAtDesc(UUID donorUserId);

    List<MedicineDonation> findByPharmacyIdOrderByCreatedAtDesc(UUID pharmacyId);

    List<MedicineDonation> findByPharmacyIdAndStatusOrderByCreatedAtDesc(UUID pharmacyId, String status);

    List<MedicineDonation> findByPharmacyIdInOrderByCreatedAtDesc(Collection<UUID> pharmacyIds);

    List<MedicineDonation> findByPharmacyIdInAndStatusOrderByCreatedAtDesc(Collection<UUID> pharmacyIds, String status);

    List<MedicineDonation> findByStatusOrderByCreatedAtDesc(String status);

    List<MedicineDonation> findAllByOrderByCreatedAtDesc();

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select md from MedicineDonation md where md.id = :id")
    Optional<MedicineDonation> findByIdForUpdate(@Param("id") UUID id);
}
