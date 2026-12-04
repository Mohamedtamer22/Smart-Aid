package com.smartaid.platform.healthcare;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;

public interface BloodDonationOfferRepository extends JpaRepository<BloodDonationOffer, UUID> {
    List<BloodDonationOffer> findByDonorUserIdOrderByCreatedAtDesc(UUID donorUserId);

    List<BloodDonationOffer> findByBloodBankIdOrderByCreatedAtDesc(UUID bloodBankId);

    List<BloodDonationOffer> findByBloodBankIdAndStatusOrderByCreatedAtDesc(UUID bloodBankId, String status);

    List<BloodDonationOffer> findByBloodBankIdInOrBloodBankIdIsNullOrderByCreatedAtDesc(Collection<UUID> bloodBankIds);

    List<BloodDonationOffer> findByStatusOrderByCreatedAtDesc(String status);

    List<BloodDonationOffer> findAllByOrderByCreatedAtDesc();
}
