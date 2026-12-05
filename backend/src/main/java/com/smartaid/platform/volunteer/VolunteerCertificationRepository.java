package com.smartaid.platform.volunteer;

import java.time.Instant;
import java.util.UUID;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.Repository;

public interface VolunteerCertificationRepository extends Repository<VolunteerProfile, UUID> {
    @Query(value = "select exists(select 1 from volunteer_certifications where volunteer_id = :volunteerId and verified_at is not null and expires_at > :now)", nativeQuery = true)
    boolean hasValidCertification(UUID volunteerId, Instant now);

    @Modifying
    @Query(value = """
        insert into volunteer_certifications (volunteer_id, certification_id, verified_at, expires_at)
        select tr.user_id, c.id, tr.completed_at, tr.completed_at + interval '730 days'
        from training_results tr
        join training_courses tc on tc.id = tr.course_id
        join certifications c on c.code = case
            when upper(tc.title) like '%CPR%' then 'CPR_AED'
            when upper(tc.title) like '%BLEED%' then 'FIRST_AID'
            else 'PARAMEDIC'
        end
        where tr.user_id = :volunteerId and tr.score >= 80.0
        on conflict (volunteer_id, certification_id) do nothing
        """, nativeQuery = true)
    void syncFromPassedTraining(UUID volunteerId);
}
