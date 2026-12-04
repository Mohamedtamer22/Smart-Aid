package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface PharmacyRepository extends JpaRepository<Pharmacy, UUID> {
    List<Pharmacy> findByVerifiedTrueOrderByNameAsc();
    List<Pharmacy> findByVerifiedTrueAndEmergencySuppliesAvailableTrueOrderByNameAsc();
    boolean existsByIdAndOwnerUserId(UUID id, UUID ownerUserId);
    List<Pharmacy> findByOwnerUserId(UUID ownerUserId);
    Optional<Pharmacy> findFirstByName(String name);
    List<Pharmacy> findByVerificationStatusOrderByCreatedAtAsc(String verificationStatus);
}
