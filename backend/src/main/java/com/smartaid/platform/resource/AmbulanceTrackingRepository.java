package com.smartaid.platform.resource;

import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface AmbulanceTrackingRepository extends JpaRepository<AmbulanceTracking, UUID> {
    List<AmbulanceTracking> findTop50ByAmbulanceIdOrderByRecordedAtDesc(UUID ambulanceId);
}
