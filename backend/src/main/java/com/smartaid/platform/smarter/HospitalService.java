package com.smartaid.platform.smarter;

import com.smartaid.platform.audit.AuditService;
import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.MedicalHandover;
import com.smartaid.platform.healthcare.MedicalHandoverRepository;
import com.smartaid.platform.healthcare.OrganizationAccessGuard;
import com.smartaid.platform.incident.EmergencyNotificationService;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentService;
import com.smartaid.platform.incident.IncidentStatusHistory;
import com.smartaid.platform.incident.IncidentStatusHistoryRepository;
import com.smartaid.platform.resource.Ambulance;
import com.smartaid.platform.resource.AmbulanceRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.core.Authentication;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class HospitalService {
    private final HospitalRepository hospitals;
    private final HospitalCapabilityRepository capabilities;
    private final OrganizationAccessGuard orgGuard;
    private final IncidentRepository incidents;
    private final IncidentService incidentService;
    private final IncidentStatusHistoryRepository history;
    private final MedicalHandoverRepository handovers;
    private final AmbulanceRepository ambulances;
    private final UserAccountRepository users;
    private final AuditService audit;
    private final EmergencyNotificationService emergencyNotifications;
    private final JdbcTemplate jdbc;

    public HospitalService(HospitalRepository hospitals, HospitalCapabilityRepository capabilities) {
        this(hospitals, capabilities, null, null, null, null, null, null, null, null, null, null);
    }

    @Autowired
    public HospitalService(
            HospitalRepository hospitals,
            HospitalCapabilityRepository capabilities,
            OrganizationAccessGuard orgGuard,
            IncidentRepository incidents,
            IncidentService incidentService,
            IncidentStatusHistoryRepository history,
            MedicalHandoverRepository handovers,
            AmbulanceRepository ambulances,
            UserAccountRepository users,
            AuditService audit,
            EmergencyNotificationService emergencyNotifications,
            JdbcTemplate jdbc
    ) {
        this.hospitals = hospitals;
        this.capabilities = capabilities;
        this.orgGuard = orgGuard;
        this.incidents = incidents;
        this.incidentService = incidentService;
        this.history = history;
        this.handovers = handovers;
        this.ambulances = ambulances;
        this.users = users;
        this.audit = audit;
        this.emergencyNotifications = emergencyNotifications;
        this.jdbc = jdbc;
    }

    @Transactional(readOnly = true)
    public List<HospitalDtos.HospitalResponse> listVerifiedHospitals() {
        List<Hospital> verified = hospitals.findByVerifiedTrue();
        return enrichAll(verified);
    }

    @Transactional(readOnly = true)
    public HospitalDtos.HospitalResponse getHospital(UUID id) {
        Hospital hospital = hospitals.findById(id)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));
        List<UUID> ids = List.of(hospital.getId());
        Map<UUID, List<String>> specMap = groupByHospitalId(capabilities.findVerifiedSpecialtiesByHospitalIds(ids));
        Map<UUID, List<String>> resMap = groupByHospitalId(capabilities.findAvailableResourcesByHospitalIds(ids));
        return toResponse(
                hospital,
                specMap.getOrDefault(hospital.getId(), List.of()),
                resMap.getOrDefault(hospital.getId(), List.of())
        );
    }

    @Transactional
    public HospitalDtos.HospitalCapacityResponse updateCapacity(
            Authentication authentication,
            UUID hospitalId,
            HospitalDtos.UpdateCapacityRequest request
    ) {
        if (orgGuard != null) {
            orgGuard.assertHospitalAccess(authentication, hospitalId);
        }
        Hospital hospital = hospitals.findById(hospitalId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));
        hospital.setEstimatedCongestion(request.estimatedCongestion());
        if (request.erBedsAvailable() != null) {
            hospital.setErBedsAvailable(request.erBedsAvailable());
        }
        if (request.icuBedsAvailable() != null) {
            hospital.setIcuBedsAvailable(request.icuBedsAvailable());
        }
        hospital.setUpdatedAt(Instant.now());
        Hospital saved = hospitals.save(hospital);
        if (audit != null && authentication != null && authentication.getPrincipal() instanceof UUID actorId) {
            audit.record(actorId, "HOSPITAL_CAPACITY_UPDATED", "HOSPITAL", saved.getId());
        }
        return new HospitalDtos.HospitalCapacityResponse(
                saved.getId().toString(),
                saved.getName(),
                saved.getEstimatedCongestion(),
                saved.getUpdatedAt(),
                request.sourceNote() != null ? request.sourceNote() : "Hospital Staff Manual Update"
        );
    }

    @Transactional
    public HospitalDtos.HospitalResponse updateCapabilities(
            Authentication authentication,
            UUID hospitalId,
            HospitalDtos.UpdateCapabilitiesRequest request
    ) {
        if (orgGuard != null) {
            orgGuard.assertHospitalAccess(authentication, hospitalId);
        }
        Hospital hospital = hospitals.findById(hospitalId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));

        if (request.erBedsAvailable() != null) hospital.setErBedsAvailable(request.erBedsAvailable());
        if (request.icuBedsAvailable() != null) hospital.setIcuBedsAvailable(request.icuBedsAvailable());
        if (request.totalErBeds() != null) hospital.setTotalErBeds(request.totalErBeds());
        if (request.totalIcuBeds() != null) hospital.setTotalIcuBeds(request.totalIcuBeds());
        hospital.setUpdatedAt(Instant.now());
        hospitals.save(hospital);

        if (jdbc != null && request.specialties() != null) {
            jdbc.update("DELETE FROM hospital_specialties WHERE hospital_id = ?", hospitalId);
            for (String spec : normalizeCodes(request.specialties())) {
                jdbc.update(
                        "INSERT INTO hospital_specialties (hospital_id, specialty, verified) VALUES (?, ?, true) ON CONFLICT DO NOTHING",
                        hospitalId, spec
                );
            }
        }
        if (jdbc != null && request.resources() != null) {
            jdbc.update("DELETE FROM hospital_resources WHERE hospital_id = ?", hospitalId);
            for (String res : normalizeCodes(request.resources())) {
                jdbc.update(
                        "INSERT INTO hospital_resources (hospital_id, resource_code, available, verified_at) VALUES (?, ?, true, now()) ON CONFLICT (hospital_id, resource_code) DO UPDATE SET available = true, verified_at = now()",
                        hospitalId, res
                );
            }
        }

        if (audit != null && authentication != null && authentication.getPrincipal() instanceof UUID actorId) {
            audit.record(actorId, "HOSPITAL_CAPABILITIES_UPDATED", "HOSPITAL", hospitalId);
        }
        return getHospital(hospitalId);
    }

    @Transactional(readOnly = true)
    public HospitalDtos.HospitalCasesResponse getMyCases(Authentication authentication) {
        UUID actorId = orgGuard.userId(authentication);
        UUID hospitalId = orgGuard.requireVerifiedHospitalId(actorId);
        Hospital hospital = hospitals.findById(hospitalId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "HOSPITAL_NOT_FOUND", "Hospital was not found"));

        Map<UUID, Incident> incidentMap = new LinkedHashMap<>();
        for (Incident inc : incidents.findByAssignedHospitalIdOrderByCreatedAtDesc(hospitalId)) {
            if (inc.getId() != null) {
                incidentMap.put(inc.getId(), inc);
            }
        }

        List<MedicalHandover> hospHandovers = handovers.findByReceivingHospitalIdOrderByCreatedAtDesc(hospitalId);
        Map<UUID, MedicalHandover> handoverByIncident = new HashMap<>();
        List<UUID> missingIncidentIds = new ArrayList<>();
        for (MedicalHandover ho : hospHandovers) {
            handoverByIncident.putIfAbsent(ho.getIncidentId(), ho);
            if (!incidentMap.containsKey(ho.getIncidentId())) {
                missingIncidentIds.add(ho.getIncidentId());
            }
        }
        if (!missingIncidentIds.isEmpty()) {
            incidents.findAllById(missingIncidentIds).forEach(inc -> incidentMap.putIfAbsent(inc.getId(), inc));
        }

        List<HospitalDtos.HospitalCaseItem> items = buildCaseItems(new ArrayList<>(incidentMap.values()), handoverByIncident);
        return new HospitalDtos.HospitalCasesResponse(hospitalId, hospital.getName(), items);
    }

    @Transactional
    public HospitalDtos.HospitalCaseItem acknowledgeCase(
            Authentication authentication,
            UUID incidentId,
            HospitalDtos.HospitalCaseAckRequest request
    ) {
        UUID actorId = orgGuard.userId(authentication);
        Incident incident = incidents.findById(incidentId)
                .orElseThrow(() -> new ApiException(HttpStatus.NOT_FOUND, "INCIDENT_NOT_FOUND", "Incident was not found"));

        UUID hospitalId;
        if (orgGuard.isAdmin(authentication) && !orgGuard.hasRole(authentication, "HOSPITAL")) {
            hospitalId = incident.getAssignedHospitalId();
            if (hospitalId == null) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "HOSPITAL_NOT_ASSIGNED", "Incident has no assigned hospital");
            }
        } else {
            hospitalId = orgGuard.requireVerifiedHospitalId(actorId);
            boolean isAssigned = hospitalId.equals(incident.getAssignedHospitalId());
            boolean hasHandover = handovers != null && handovers.findByReceivingHospitalIdOrderByCreatedAtDesc(hospitalId)
                    .stream().anyMatch(h -> incidentId.equals(h.getIncidentId()));
            if (!isAssigned && !hasHandover) {
                throw new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED",
                        "Incident is not routed to your verified hospital");
            }
        }

        boolean accepted = Boolean.TRUE.equals(request.accepted());
        String baseNote = accepted
                ? "Hospital ER acknowledged and accepted incoming case"
                : "Hospital ER flagged incoming case for diversion";
        String fullNote = request.notes() != null && !request.notes().isBlank()
                ? baseNote + ": " + request.notes().trim()
                : baseNote;

        if (history != null) {
            history.save(new IncidentStatusHistory(incidentId, incident.getStatus(), incident.getStatus(), actorId, fullNote));
        }
        if (incidentService != null) {
            incidentService.broadcastUpdate(incident);
        }
        if (emergencyNotifications != null) {
            emergencyNotifications.notifyHospitalCaseAcknowledged(incident, actorId, hospitalId, accepted, request.notes());
        }
        if (audit != null) {
            audit.record(actorId, accepted ? "HOSPITAL_CASE_ACCEPTED" : "HOSPITAL_CASE_DIVERTED",
                    "INCIDENT", incidentId, Map.of("hospitalId", hospitalId.toString(), "accepted", accepted));
        }

        MedicalHandover ho = handovers != null
                ? handovers.findFirstByIncidentIdOrderByCreatedAtDesc(incidentId)
                        .filter(h -> hospitalId.equals(h.getReceivingHospitalId()))
                        .orElse(null)
                : null;
        Map<UUID, MedicalHandover> hoMap = ho != null ? Map.of(incidentId, ho) : Map.of();
        return buildCaseItems(List.of(incident), hoMap).get(0);
    }

    private List<HospitalDtos.HospitalCaseItem> buildCaseItems(
            List<Incident> incidentList,
            Map<UUID, MedicalHandover> handoverByIncident
    ) {
        Set<UUID> ambulanceIds = incidentList.stream()
                .map(Incident::getAssignedAmbulanceId)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        Map<UUID, String> callSigns = new HashMap<>();
        if (ambulances != null && !ambulanceIds.isEmpty()) {
            ambulances.findAllById(ambulanceIds).forEach((Ambulance a) -> callSigns.put(a.getId(), a.getCallSign()));
        }

        Set<UUID> doctorIds = incidentList.stream()
                .map(Incident::getAssignedDoctorId)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        Map<UUID, String> doctorNames = new HashMap<>();
        if (users != null && !doctorIds.isEmpty()) {
            users.findAllById(doctorIds).forEach((UserAccount u) -> doctorNames.put(u.getId(), u.getDisplayName()));
        }

        return incidentList.stream().map(inc -> {
            MedicalHandover ho = handoverByIncident.get(inc.getId());
            return new HospitalDtos.HospitalCaseItem(
                    inc.getId(),
                    inc.getEmergencyType() != null ? inc.getEmergencyType().getCode() : "OTHER",
                    inc.getStatus().name(),
                    inc.getPriority(),
                    inc.getTriageTag(),
                    inc.getLatitude(),
                    inc.getLongitude(),
                    inc.getAssignedAmbulanceId(),
                    inc.getAssignedAmbulanceId() != null ? callSigns.get(inc.getAssignedAmbulanceId()) : null,
                    inc.getAssignedDoctorId(),
                    inc.getAssignedDoctorId() != null ? doctorNames.get(inc.getAssignedDoctorId()) : null,
                    inc.getEtaToHospitalMinutes(),
                    inc.getCreatedAt(),
                    ho != null ? ho.getId() : null,
                    ho != null ? ho.getHandoverStatus() : null,
                    ho != null ? ho.getTriageSummary() : null,
                    ho != null ? ho.getTransferredAt() : null
            );
        }).toList();
    }

    @Transactional(readOnly = true)
    public List<HospitalDtos.HospitalResponse> enrichAll(List<Hospital> list) {
        if (list == null || list.isEmpty()) {
            return List.of();
        }
        List<UUID> hospitalIds = list.stream()
                .map(Hospital::getId)
                .filter(Objects::nonNull)
                .distinct()
                .toList();
        Map<UUID, List<String>> specMap = hospitalIds.isEmpty()
                ? Map.of()
                : groupByHospitalId(capabilities.findVerifiedSpecialtiesByHospitalIds(hospitalIds));
        Map<UUID, List<String>> resMap = hospitalIds.isEmpty()
                ? Map.of()
                : groupByHospitalId(capabilities.findAvailableResourcesByHospitalIds(hospitalIds));

        return list.stream()
                .map(h -> toResponse(
                        h,
                        specMap.getOrDefault(h.getId(), List.of()),
                        resMap.getOrDefault(h.getId(), List.of())
                ))
                .sorted(Comparator.comparing(HospitalDtos.HospitalResponse::name, String.CASE_INSENSITIVE_ORDER))
                .toList();
    }

    public HospitalDtos.HospitalResponse toResponse(Hospital h, List<String> specialties, List<String> resources) {
        String name = h.getName();
        boolean sandboxData = name != null && (name.startsWith("DEMO") || name.toUpperCase(Locale.ROOT).contains("SANDBOX"));
        return new HospitalDtos.HospitalResponse(
                h.getId() != null ? h.getId().toString() : null,
                name,
                h.getLatitude(),
                h.getLongitude(),
                h.getEstimatedCongestion(),
                h.isVerified(),
                specialties != null ? List.copyOf(specialties) : List.of(),
                resources != null ? List.copyOf(resources) : List.of(),
                sandboxData,
                h.getUpdatedAt(),
                h.getErBedsAvailable(),
                h.getIcuBedsAvailable(),
                h.getTotalErBeds(),
                h.getTotalIcuBeds()
        );
    }

    private List<String> normalizeCodes(List<String> raw) {
        return raw.stream()
                .filter(Objects::nonNull)
                .map(String::trim)
                .filter(s -> !s.isEmpty())
                .map(s -> s.toUpperCase(Locale.ROOT))
                .distinct()
                .toList();
    }

    private Map<UUID, List<String>> groupByHospitalId(List<Object[]> rows) {
        Map<UUID, List<String>> result = new HashMap<>();
        if (rows == null) {
            return result;
        }
        for (Object[] row : rows) {
            if (row == null || row.length < 2 || row[0] == null || row[1] == null) {
                continue;
            }
            UUID hospitalId = row[0] instanceof UUID u ? u : UUID.fromString(row[0].toString());
            result.computeIfAbsent(hospitalId, ignored -> new ArrayList<>()).add(row[1].toString());
        }
        return result;
    }
}
