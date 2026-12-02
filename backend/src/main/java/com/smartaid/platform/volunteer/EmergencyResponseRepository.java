package com.smartaid.platform.volunteer;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface EmergencyResponseRepository extends JpaRepository<EmergencyResponse, UUID> {
    Optional<EmergencyResponse> findByIncidentId(UUID incidentId);
    List<EmergencyResponse> findAllByIncidentId(UUID incidentId);
    List<EmergencyResponse> findAllByIncidentIdIn(Collection<UUID> incidentIds);
    Optional<EmergencyResponse> findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(UUID volunteerId, Collection<MissionStatus> statuses);
    boolean existsByIncidentIdAndVolunteerId(UUID incidentId, UUID volunteerId);
    long countByIncidentIdAndResponseStatusIn(UUID incidentId, Collection<MissionStatus> statuses);
    long countByResponseStatusIn(Collection<MissionStatus> statuses);
    List<EmergencyResponse> findAllByResponseStatusIn(Collection<MissionStatus> statuses);

    @Query("select er.incidentId, count(er) from EmergencyResponse er where er.incidentId in :incidentIds and er.responseStatus in :statuses group by er.incidentId")
    List<Object[]> countByIncidentIdsAndResponseStatusIn(@Param("incidentIds") Collection<UUID> incidentIds, @Param("statuses") Collection<MissionStatus> statuses);
}
