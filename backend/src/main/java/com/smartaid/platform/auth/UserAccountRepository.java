package com.smartaid.platform.auth;

import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface UserAccountRepository extends JpaRepository<UserAccount, UUID> {
    Optional<UserAccount> findByEmailIgnoreCase(String email);

    List<UserAccount> findByEnabledTrue();

    boolean existsByIdAndEnabledTrue(UUID id);

    @Query("select distinct u.id from UserAccount u join u.roles r where u.enabled = true and r.code in :roleCodes")
    List<UUID> findEnabledUserIdsByRoleCodes(@Param("roleCodes") Collection<String> roleCodes);
}
