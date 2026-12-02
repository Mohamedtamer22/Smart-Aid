package com.smartaid.platform.smarter;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;
import org.springframework.data.repository.query.Param;

public interface HospitalCapabilityRepository extends Repository<Hospital, UUID> {
    @Query(value = "select exists(select 1 from hospital_specialties where hospital_id = :hospitalId and specialty = :specialty and verified = true)", nativeQuery = true)
    boolean hasSpecialty(UUID hospitalId, String specialty);

    @Query(value = "select exists(select 1 from hospital_resources where hospital_id = :hospitalId and resource_code = :resourceCode and available = true and verified_at is not null)", nativeQuery = true)
    boolean hasAvailableResource(UUID hospitalId, String resourceCode);

    @Query(value = "SELECT hospital_id, specialty FROM hospital_specialties WHERE hospital_id IN (:hospitalIds) AND verified = true ORDER BY specialty", nativeQuery = true)
    List<Object[]> findVerifiedSpecialtiesByHospitalIds(@Param("hospitalIds") Collection<UUID> hospitalIds);

    @Query(value = "SELECT hospital_id, resource_code FROM hospital_resources WHERE hospital_id IN (:hospitalIds) AND available = true AND verified_at IS NOT NULL ORDER BY resource_code", nativeQuery = true)
    List<Object[]> findAvailableResourcesByHospitalIds(@Param("hospitalIds") Collection<UUID> hospitalIds);
}
