package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BloodBankRepository extends JpaRepository<BloodBank, UUID> {
    List<BloodBank> findByVerifiedTrueOrderByNameAsc();
    boolean existsByIdAndOwnerUserId(UUID id, UUID ownerUserId);
    List<BloodBank> findByOwnerUserId(UUID ownerUserId);
    Optional<BloodBank> findFirstByName(String name);
    List<BloodBank> findByVerificationStatusOrderByCreatedAtAsc(String verificationStatus);
}
