package com.smartaid.platform.healthcare;

import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

public interface MedicalHandoverRepository extends JpaRepository<MedicalHandover, UUID> {
    Optional<MedicalHandover> findFirstByIncidentIdOrderByCreatedAtDesc(UUID incidentId);
    List<MedicalHandover> findByHandoverStatusOrderByCreatedAtDesc(String handoverStatus);
    List<MedicalHandover> findAllByOrderByCreatedAtDesc();

    @Query("select distinct m.incidentId from MedicalHandover m where m.incidentId is not null")
    Set<UUID> findDistinctIncidentIds();
}
