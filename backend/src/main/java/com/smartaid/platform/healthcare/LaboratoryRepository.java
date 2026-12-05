package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface LaboratoryRepository extends JpaRepository<Laboratory, UUID> {
    List<Laboratory> findByVerifiedTrueOrderByNameAsc();
    boolean existsByIdAndOwnerUserId(UUID id, UUID ownerUserId);
    List<Laboratory> findByOwnerUserId(UUID ownerUserId);
    Optional<Laboratory> findFirstByName(String name);
    List<Laboratory> findByVerificationStatusOrderByCreatedAtAsc(String verificationStatus);
}
