package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

import java.util.Optional;

public interface MedicalProviderRepository extends JpaRepository<MedicalProvider, UUID> {
    List<MedicalProvider> findByVerifiedTrueOrderByNameAsc();
    List<MedicalProvider> findByVerifiedTrueAndProviderTypeIgnoreCaseOrderByNameAsc(String providerType);
    boolean existsByIdAndOwnerUserId(UUID id, UUID ownerUserId);
    Optional<MedicalProvider> findFirstByOwnerUserId(UUID ownerUserId);
    Optional<MedicalProvider> findFirstByName(String name);
    List<MedicalProvider> findByOwnerUserId(UUID ownerUserId);
    List<MedicalProvider> findByVerifiedFalseOrderByCreatedAtAsc();
}
