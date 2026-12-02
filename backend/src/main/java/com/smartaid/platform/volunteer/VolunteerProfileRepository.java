package com.smartaid.platform.volunteer;

import jakarta.persistence.LockModeType;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface VolunteerProfileRepository extends JpaRepository<VolunteerProfile, UUID> {
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select vp from VolunteerProfile vp where vp.userId = :userId")
    Optional<VolunteerProfile> findByIdForUpdate(@Param("userId") UUID userId);

    List<VolunteerProfile> findByAvailableTrueAndVerifiedTrue();
    long countByVerifiedFalse();
    long countByVerifiedTrue();
}
