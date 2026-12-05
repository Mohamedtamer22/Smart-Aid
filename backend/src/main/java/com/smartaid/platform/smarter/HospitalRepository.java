package com.smartaid.platform.smarter;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface HospitalRepository extends JpaRepository<Hospital, UUID> {
    List<Hospital> findByVerifiedTrue();
    List<Hospital> findByVerifiedFalse();
    Optional<Hospital> findFirstByName(String name);
}
