package com.smartaid.platform.demo;

import com.smartaid.platform.auth.HospitalPartnerRequest;
import com.smartaid.platform.auth.HospitalPartnerRequestRepository;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Idempotently and non-destructively links seeded demo organization accounts to their
 * corresponding demo facilities when present in PostgreSQL, without ever altering
 * non-demo accounts or overwriting existing non-null ownership.
 */
@Component
@Order(10)
public class DemoOrganizationLinkSynchronizer implements ApplicationRunner {
    private static final Logger log = LoggerFactory.getLogger(DemoOrganizationLinkSynchronizer.class);

    public static final String DEMO_HOSPITAL_NAME = "DEMO • Nile Cardiac Center";
    public static final String DEMO_PHARMACY_NAME = "DEMO • Nile 24/7 Emergency Pharmacy";
    public static final String DEMO_BLOOD_BANK_NAME = "DEMO • National Central Blood Bank";
    public static final String DEMO_LAB_NAME = "DEMO • Cairo Diagnostics & Pathology Lab";
    public static final String DEMO_DOCTOR_PROVIDER_NAME = "DEMO • Dr. Amina Hassan (Cardiology)";

    private final UserAccountRepository users;
    private final HospitalRepository hospitals;
    private final HospitalPartnerRequestRepository hospitalPartnerRequests;
    private final PharmacyRepository pharmacies;
    private final BloodBankRepository bloodBanks;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository medicalProviders;

    public DemoOrganizationLinkSynchronizer(
            UserAccountRepository users,
            HospitalRepository hospitals,
            HospitalPartnerRequestRepository hospitalPartnerRequests,
            PharmacyRepository pharmacies,
            BloodBankRepository bloodBanks,
            LaboratoryRepository laboratories,
            MedicalProviderRepository medicalProviders
    ) {
        this.users = users;
        this.hospitals = hospitals;
        this.hospitalPartnerRequests = hospitalPartnerRequests;
        this.pharmacies = pharmacies;
        this.bloodBanks = bloodBanks;
        this.laboratories = laboratories;
        this.medicalProviders = medicalProviders;
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        synchronize();
    }

    @Transactional
    public void synchronize() {
        linkDemoHospital();
        linkDemoPharmacy();
        linkDemoBloodBank();
        linkDemoLaboratory();
        linkDemoDoctor();
    }

    private void linkDemoHospital() {
        UserAccount hospitalUser = users.findByEmailIgnoreCase(SmartAidDemoSeeder.HOSPITAL_EMAIL).orElse(null);
        Hospital hospital = hospitals.findFirstByName(DEMO_HOSPITAL_NAME).orElse(null);
        if (hospitalUser == null || hospital == null) {
            return;
        }
        HospitalPartnerRequest existing = hospitalPartnerRequests.findByUserId(hospitalUser.getId()).orElse(null);
        if (existing == null) {
            HospitalPartnerRequest req = new HospitalPartnerRequest(
                    hospitalUser.getId(),
                    DEMO_HOSPITAL_NAME,
                    "DEMO-REG-001"
            );
            req.setStatus("APPROVED");
            req.setHospitalId(hospital.getId());
            req.setReviewedAt(Instant.now());
            req.setReviewNotes("Demo organization ownership synchronized");
            req.setLatitude(hospital.getLatitude());
            req.setLongitude(hospital.getLongitude());
            hospitalPartnerRequests.save(req);
            log.info("Linked demo hospital user {} to hospital {}", SmartAidDemoSeeder.HOSPITAL_EMAIL, hospital.getId());
        } else if (existing.getHospitalId() == null) {
            existing.setStatus("APPROVED");
            existing.setHospitalId(hospital.getId());
            existing.setReviewedAt(Instant.now());
            existing.setReviewNotes("Demo organization ownership synchronized");
            hospitalPartnerRequests.save(existing);
            log.info("Backfilled hospitalId {} for demo hospital user {}", hospital.getId(), SmartAidDemoSeeder.HOSPITAL_EMAIL);
        }
    }

    private void linkDemoPharmacy() {
        UserAccount pharmacist = users.findByEmailIgnoreCase(SmartAidDemoSeeder.PHARMACIST_EMAIL).orElse(null);
        if (pharmacist == null) {
            return;
        }
        pharmacies.findFirstByName(DEMO_PHARMACY_NAME).ifPresent(pharmacy -> {
            if (pharmacy.getOwnerUserId() == null) {
                pharmacy.setOwnerUserId(pharmacist.getId());
                pharmacy.setVerified(true);
                pharmacy.setVerificationStatus("VERIFIED");
                pharmacy.setVerifiedAt(Instant.now());
                pharmacies.save(pharmacy);
                log.info("Linked demo pharmacist {} to pharmacy {}", SmartAidDemoSeeder.PHARMACIST_EMAIL, pharmacy.getId());
            }
        });
    }

    private void linkDemoBloodBank() {
        UserAccount staff = users.findByEmailIgnoreCase(SmartAidDemoSeeder.BLOOD_BANK_EMAIL).orElse(null);
        if (staff == null) {
            return;
        }
        bloodBanks.findFirstByName(DEMO_BLOOD_BANK_NAME).ifPresent(bank -> {
            if (bank.getOwnerUserId() == null) {
                bank.setOwnerUserId(staff.getId());
                bank.setVerified(true);
                bank.setVerificationStatus("VERIFIED");
                bank.setVerifiedAt(Instant.now());
                bloodBanks.save(bank);
                log.info("Linked demo blood bank staff {} to blood bank {}", SmartAidDemoSeeder.BLOOD_BANK_EMAIL, bank.getId());
            }
        });
    }

    private void linkDemoLaboratory() {
        UserAccount labStaff = users.findByEmailIgnoreCase(SmartAidDemoSeeder.LAB_EMAIL).orElse(null);
        if (labStaff == null) {
            return;
        }
        laboratories.findFirstByName(DEMO_LAB_NAME).ifPresent(lab -> {
            if (lab.getOwnerUserId() == null) {
                lab.setOwnerUserId(labStaff.getId());
                lab.setVerified(true);
                lab.setVerificationStatus("VERIFIED");
                lab.setVerifiedAt(Instant.now());
                laboratories.save(lab);
                log.info("Linked demo lab staff {} to laboratory {}", SmartAidDemoSeeder.LAB_EMAIL, lab.getId());
            }
        });
    }

    private void linkDemoDoctor() {
        UserAccount doctor = users.findByEmailIgnoreCase(SmartAidDemoSeeder.DOCTOR_EMAIL).orElse(null);
        if (doctor == null) {
            return;
        }
        medicalProviders.findFirstByName(DEMO_DOCTOR_PROVIDER_NAME).ifPresent(provider -> {
            if (provider.getOwnerUserId() == null) {
                provider.setOwnerUserId(doctor.getId());
                provider.setVerified(true);
                medicalProviders.save(provider);
                log.info("Linked demo doctor {} to medical provider {}", SmartAidDemoSeeder.DOCTOR_EMAIL, provider.getId());
            }
        });
    }
}
