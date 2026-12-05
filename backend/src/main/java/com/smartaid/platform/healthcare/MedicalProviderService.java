package com.smartaid.platform.healthcare;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.smarter.Hospital;
import com.smartaid.platform.smarter.HospitalRepository;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MedicalProviderService {
    private static final Map<String, Set<String>> APPOINTMENT_TRANSITIONS = Map.of(
            "SCHEDULED", Set.of("CONFIRMED", "COMPLETED", "CANCELLED"),
            "CONFIRMED", Set.of("COMPLETED", "CANCELLED"),
            "COMPLETED", Set.of(),
            "CANCELLED", Set.of()
    );

    private final MedicalProviderRepository medicalProviders;
    private final ProviderAppointmentRepository providerAppointments;
    private final IncidentRepository incidents;
    private final MedicalHandoverRepository handovers;
    private final HospitalRepository hospitals;
    private final UserAccountRepository users;
    private final OrganizationAccessGuard orgGuard;
    private final AuditService audit;
    private final HealthcareNotificationService notifications;

    @Autowired
    public MedicalProviderService(
            MedicalProviderRepository medicalProviders,
            ProviderAppointmentRepository providerAppointments,
            IncidentRepository incidents,
            MedicalHandoverRepository handovers,
            HospitalRepository hospitals,
            UserAccountRepository users,
            OrganizationAccessGuard orgGuard,
            AuditService audit,
            HealthcareNotificationService notifications
    ) {
        this.medicalProviders = medicalProviders;
        this.providerAppointments = providerAppointments;
        this.incidents = incidents;
        this.handovers = handovers;
        this.hospitals = hospitals;
        this.users = users;
        this.orgGuard = orgGuard;
        this.audit = audit;
        this.notifications = notifications;
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.MedicalProviderResponse> listMedicalProviders(String providerType) {
        List<MedicalProvider> list = (providerType == null || providerType.isBlank())
                ? medicalProviders.findByVerifiedTrueOrderByNameAsc()
                : medicalProviders.findByVerifiedTrueAndProviderTypeIgnoreCaseOrderByNameAsc(providerType.trim());
        return list.stream().map(this::toProviderResponse).toList();
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicalProviderResponse getMedicalProvider(UUID providerId) {
        return toProviderResponse(findProvider(providerId));
    }

    @Transactional
    public HealthcareDtos.MedicalProviderResponse createMedicalProvider(
            Authentication auth,
            HealthcareDtos.CreateMedicalProviderRequest req
    ) {
        UUID actorId = orgGuard.userId(auth);
        MedicalProvider provider = new MedicalProvider(
                req.name().trim(),
                req.providerType(),
                req.specialty(),
                req.address().trim(),
                req.latitude(),
                req.longitude(),
                req.phone(),
                true,
                Boolean.TRUE.equals(req.telemedicineEnabled())
        );
        if (orgGuard.hasRole(auth, "DOCTOR")) {
            provider.setOwnerUserId(actorId);
        }
        MedicalProvider saved = medicalProviders.save(provider);
        audit.record(actorId, "MEDICAL_PROVIDER_CREATED", "MEDICAL_PROVIDER", saved.getId());
        return toProviderResponse(saved);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.MedicalProviderResponse getMyProviderProfile(UUID doctorUserId) {
        MedicalProvider provider = medicalProviders.findFirstByOwnerUserId(doctorUserId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PROVIDER_NOT_FOUND",
                        "No linked medical provider profile found for this doctor account"));
        return toProviderResponse(provider);
    }

    @Transactional
    public HealthcareDtos.MedicalProviderResponse updateMyDuty(
            UUID doctorUserId,
            HealthcareDtos.DoctorDutyRequest req
    ) {
        MedicalProvider provider = medicalProviders.findFirstByOwnerUserId(doctorUserId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PROVIDER_NOT_FOUND",
                        "No linked medical provider profile found for this doctor account"));
        provider.setOnDuty(Boolean.TRUE.equals(req.onDuty()));
        if (req.telemedicineEnabled() != null) {
            provider.setTelemedicineEnabled(req.telemedicineEnabled());
        }
        MedicalProvider saved = medicalProviders.save(provider);
        audit.record(doctorUserId, "DOCTOR_DUTY_UPDATED", "MEDICAL_PROVIDER", saved.getId(),
                Map.of("onDuty", saved.isOnDuty(), "telemedicineEnabled", saved.isTelemedicineEnabled()));
        return toProviderResponse(saved);
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.DoctorCasesResponse getMyCases(UUID doctorUserId) {
        MedicalProvider provider = medicalProviders.findFirstByOwnerUserId(doctorUserId).orElse(null);
        List<Incident> assignedIncidents = incidents != null
                ? incidents.findByAssignedDoctorIdOrderByCreatedAtDesc(doctorUserId)
                : List.of();
        List<UUID> incIds = assignedIncidents.stream().map(Incident::getId).filter(Objects::nonNull).toList();
        Map<UUID, MedicalHandover> handoverByIncident = new HashMap<>();
        if (handovers != null && !incIds.isEmpty()) {
            for (MedicalHandover ho : handovers.findByIncidentIdInOrderByCreatedAtDesc(incIds)) {
                handoverByIncident.putIfAbsent(ho.getIncidentId(), ho);
            }
        }
        List<UUID> hospIds = assignedIncidents.stream()
                .map(Incident::getAssignedHospitalId)
                .filter(Objects::nonNull)
                .distinct()
                .toList();
        Map<UUID, String> hospNames = (hospitals != null && !hospIds.isEmpty())
                ? hospitals.findAllById(hospIds).stream()
                        .collect(Collectors.toMap(Hospital::getId, Hospital::getName, (a, b) -> a))
                : Map.of();

        List<HealthcareDtos.DoctorCaseItem> items = assignedIncidents.stream().map(inc -> {
            MedicalHandover ho = handoverByIncident.get(inc.getId());
            return new HealthcareDtos.DoctorCaseItem(
                    inc.getId(),
                    inc.getEmergencyType() != null ? inc.getEmergencyType().getCode() : "OTHER",
                    inc.getStatus().name(),
                    inc.getPriority(),
                    inc.getTriageTag(),
                    inc.getLatitude(),
                    inc.getLongitude(),
                    inc.getAssignedHospitalId(),
                    inc.getAssignedHospitalId() != null ? hospNames.get(inc.getAssignedHospitalId()) : null,
                    inc.getAssignedAmbulanceId(),
                    inc.getEtaToHospitalMinutes(),
                    inc.getCreatedAt(),
                    ho != null ? ho.getId() : null,
                    ho != null ? ho.getHandoverStatus() : null,
                    ho != null ? ho.getTriageSummary() : null,
                    ho != null ? ho.getVitalSigns() : null,
                    ho != null ? ho.getAllergyAlerts() : null,
                    ho != null ? ho.getTransferredAt() : null
            );
        }).toList();

        return new HealthcareDtos.DoctorCasesResponse(
                doctorUserId,
                provider != null ? provider.getId() : null,
                provider != null ? provider.getName() : null,
                provider != null && provider.isOnDuty(),
                provider != null && provider.isTelemedicineEnabled(),
                items
        );
    }

    @Transactional
    public HealthcareDtos.ProviderAppointmentResponse bookProviderAppointment(
            UUID userId,
            HealthcareDtos.CreateProviderAppointmentRequest req
    ) {
        MedicalProvider provider = findProvider(req.providerId());
        if ("TELEMEDICINE".equalsIgnoreCase(req.appointmentType()) && !provider.isTelemedicineEnabled()) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "TELEMEDICINE_UNAVAILABLE",
                    "This provider does not offer telemedicine");
        }
        ProviderAppointment saved = providerAppointments.save(new ProviderAppointment(
                userId, req.providerId(), req.scheduledAt(), req.appointmentType(), req.chiefComplaint()
        ));
        audit.record(userId, "PROVIDER_APPOINTMENT_BOOKED", "PROVIDER_APPOINTMENT", saved.getId());
        if (notifications != null) {
            notifications.notifyProviderAppointmentCreated(saved, provider, userId);
        }
        return enrichAppointment(saved);
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.ProviderAppointmentResponse> myProviderAppointments(UUID userId) {
        return enrichAppointments(providerAppointments.findByUserIdOrderByScheduledAtDesc(userId));
    }

    @Transactional(readOnly = true)
    public List<HealthcareDtos.ProviderAppointmentResponse> allProviderAppointments(Authentication auth) {
        if (orgGuard.isAdmin(auth)) {
            return enrichAppointments(providerAppointments.findAllByOrderByScheduledAtDesc());
        }
        Set<UUID> owned = orgGuard.ownedProviderIds(orgGuard.userId(auth));
        if (owned.isEmpty()) {
            return List.of();
        }
        return enrichAppointments(providerAppointments.findByProviderIdInOrderByScheduledAtDesc(owned));
    }

    @Transactional(readOnly = true)
    public HealthcareDtos.ProviderAppointmentResponse getProviderAppointment(Authentication auth, UUID appId) {
        UUID actorId = orgGuard.userId(auth);
        ProviderAppointment app = findAppointment(appId);
        if (!app.getUserId().equals(actorId)) {
            orgGuard.assertProviderOwner(auth, app.getProviderId());
        }
        return enrichAppointment(app);
    }

    @Transactional
    public HealthcareDtos.ProviderAppointmentResponse updateProviderAppointmentStatus(
            Authentication auth,
            UUID appId,
            String status,
            boolean staffEndpoint
    ) {
        UUID actorId = orgGuard.userId(auth);
        ProviderAppointment app = findAppointment(appId);
        String nextStatus = status.trim().toUpperCase(Locale.ROOT);
        String currentStatus = app.getStatus() != null ? app.getStatus().toUpperCase(Locale.ROOT) : "SCHEDULED";

        boolean patientCancelling = !staffEndpoint && "CANCELLED".equals(nextStatus) && app.getUserId().equals(actorId);
        if (!patientCancelling) {
            orgGuard.assertProviderOwner(auth, app.getProviderId());
        }

        Set<String> allowed = APPOINTMENT_TRANSITIONS.getOrDefault(currentStatus, Set.of());
        if (!allowed.contains(nextStatus)) {
            throw new ApiException(HttpStatus.CONFLICT, "INVALID_STATUS_TRANSITION",
                    "Cannot transition provider appointment from " + currentStatus + " to " + nextStatus);
        }

        app.setStatus(nextStatus);
        ProviderAppointment saved = providerAppointments.save(app);
        audit.record(actorId, "PROVIDER_APPOINTMENT_STATUS_UPDATED", "PROVIDER_APPOINTMENT", saved.getId(),
                Map.of("status", nextStatus));
        if (notifications != null) {
            MedicalProvider provider = medicalProviders.findById(saved.getProviderId()).orElse(null);
            notifications.notifyProviderAppointmentUpdated(saved, provider, actorId);
        }
        return enrichAppointment(saved);
    }

    private MedicalProvider findProvider(UUID providerId) {
        return medicalProviders.findById(providerId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "PROVIDER_NOT_FOUND", "Medical provider was not found"));
    }

    private ProviderAppointment findAppointment(UUID appId) {
        return providerAppointments.findById(appId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "APPOINTMENT_NOT_FOUND", "Provider appointment was not found"));
    }

    private HealthcareDtos.MedicalProviderResponse toProviderResponse(MedicalProvider p) {
        return new HealthcareDtos.MedicalProviderResponse(
                p.getId(), p.getName(), p.getProviderType(), p.getSpecialty(), p.getAddress(),
                p.getLatitude(), p.getLongitude(), p.getPhone(), p.isVerified(), p.isTelemedicineEnabled(),
                p.getOwnerUserId(), p.isOnDuty(), p.getConsultationFee(), p.getBio(),
                p.getCreatedAt(), p.getUpdatedAt()
        );
    }

    private HealthcareDtos.ProviderAppointmentResponse enrichAppointment(ProviderAppointment app) {
        return enrichAppointments(List.of(app)).get(0);
    }

    private List<HealthcareDtos.ProviderAppointmentResponse> enrichAppointments(List<ProviderAppointment> list) {
        if (list.isEmpty()) return List.of();
        Map<UUID, MedicalProvider> providerMap = medicalProviders.findAllById(
                list.stream().map(ProviderAppointment::getProviderId).distinct().toList()
        ).stream().collect(Collectors.toMap(MedicalProvider::getId, Function.identity(), (a, b) -> a));
        Map<UUID, String> patientNames = userNameMap(list.stream().map(ProviderAppointment::getUserId).toList());

        return list.stream().map(a -> {
            MedicalProvider p = providerMap.get(a.getProviderId());
            return new HealthcareDtos.ProviderAppointmentResponse(
                    a.getId(), a.getUserId(), a.getProviderId(), a.getScheduledAt(),
                    a.getAppointmentType(), a.getStatus(), a.getChiefComplaint(),
                    a.getCreatedAt(), a.getUpdatedAt(),
                    p != null ? p.getName() : null,
                    p != null ? p.getSpecialty() : null,
                    patientNames.get(a.getUserId())
            );
        }).toList();
    }

    private Map<UUID, String> userNameMap(Collection<UUID> ids) {
        if (users == null || ids == null || ids.isEmpty()) return Map.of();
        return users.findAllById(ids.stream().filter(Objects::nonNull).distinct().toList()).stream()
                .collect(Collectors.toMap(UserAccount::getId, UserAccount::getDisplayName, (a, b) -> a));
    }
}
