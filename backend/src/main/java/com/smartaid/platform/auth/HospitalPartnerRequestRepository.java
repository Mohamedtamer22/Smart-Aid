package com.smartaid.platform.auth;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface HospitalPartnerRequestRepository extends JpaRepository<HospitalPartnerRequest, UUID> {
    Optional<HospitalPartnerRequest> findByUserId(UUID userId);

    boolean existsByUserIdAndHospitalIdAndStatus(UUID userId, UUID hospitalId, String status);

    List<HospitalPartnerRequest> findByHospitalIdAndStatus(UUID hospitalId, String status);

    List<HospitalPartnerRequest> findByStatusOrderByCreatedAtAsc(String status);
}
