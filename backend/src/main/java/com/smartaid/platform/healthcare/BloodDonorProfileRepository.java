package com.smartaid.platform.healthcare;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BloodDonorProfileRepository extends JpaRepository<BloodDonorProfile, UUID> {
    List<BloodDonorProfile> findByAvailableTrueAndReportedBloodGroupIn(Collection<String> bloodGroups);
    List<BloodDonorProfile> findByAvailableTrueAndEligibilityDisclaimerAcceptedTrueAndReportedBloodGroupIn(Collection<String> bloodGroups);
}
