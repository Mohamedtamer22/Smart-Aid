package com.smartaid.platform.map;

import com.smartaid.platform.auth.UserAccount;
import com.smartaid.platform.auth.UserAccountRepository;
import com.smartaid.platform.config.DispatchProperties;
import com.smartaid.platform.exception.ApiException;
import com.smartaid.platform.healthcare.BloodBank;
import com.smartaid.platform.healthcare.BloodBankRepository;
import com.smartaid.platform.healthcare.Laboratory;
import com.smartaid.platform.healthcare.LaboratoryRepository;
import com.smartaid.platform.healthcare.MedicalHandoverRepository;
import com.smartaid.platform.healthcare.MedicalProvider;
import com.smartaid.platform.healthcare.MedicalProviderRepository;
import com.smartaid.platform.healthcare.Pharmacy;
import com.smartaid.platform.healthcare.PharmacyRepository;
import com.smartaid.platform.incident.Incident;
import com.smartaid.platform.incident.IncidentRepository;
import com.smartaid.platform.incident.IncidentStatus;
import com.smartaid.platform.resource.AedDeviceRepository;
import com.smartaid.platform.resource.Ambulance;
import com.smartaid.platform.resource.AmbulanceRepository;
import com.smartaid.platform.resource.ResourceDtos;
import com.smartaid.platform.smarter.HospitalDtos;
import com.smartaid.platform.smarter.HospitalService;
import com.smartaid.platform.volunteer.EmergencyResponse;
import com.smartaid.platform.volunteer.EmergencyResponseRepository;
import com.smartaid.platform.volunteer.MissionStatus;
import com.smartaid.platform.volunteer.SmartDispatchService;
import com.smartaid.platform.volunteer.VolunteerCertificationRepository;
import com.smartaid.platform.volunteer.VolunteerProfile;
import com.smartaid.platform.volunteer.VolunteerProfileRepository;
import com.smartaid.platform.volunteer.VolunteerSkillRepository;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MapService {
    public static final String PROTOTYPE_DISCLAIMER =
            "Smart Aid is a safety-aware software prototype for research and demonstration only. Map markers, ETAs, and simulated facility resources do not replace official emergency services (123 / 911) or live clinical systems.";

    private static final Set<String> VALID_PRIORITIES = Set.of("LOW", "STANDARD", "HIGH", "CRITICAL");
    private static final Set<String> VALID_EMERGENCY_TYPES = Set.of("MEDICAL", "CARDIAC", "TRAUMA", "ACCIDENT", "OTHER");
    private static final Set<String> VALID_ROUTE_PROFILES = Set.of("driving", "walking", "cycling");
    private static final List<MissionStatus> ACTIVE_MISSION_STATUSES = List.of(MissionStatus.ACCEPTED, MissionStatus.ARRIVED);

    private final IncidentRepository incidents;
    private final EmergencyResponseRepository responses;
    private final VolunteerProfileRepository volunteerProfiles;
    private final VolunteerCertificationRepository certifications;
    private final VolunteerSkillRepository volunteerSkills;
    private final UserAccountRepository users;
    private final HospitalService hospitalService;
    private final AedDeviceRepository aeds;
    private final AmbulanceRepository ambulances;
    private final MedicalHandoverRepository handovers;
    private final DispatchProperties dispatchProperties;
    private final PharmacyRepository pharmacies;
    private final BloodBankRepository bloodBanks;
    private final LaboratoryRepository laboratories;
    private final MedicalProviderRepository medicalProviders;
    private final StreetRoutingClient routingClient;

    public MapService(
            IncidentRepository incidents,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository volunteerProfiles,
            VolunteerCertificationRepository certifications,
            VolunteerSkillRepository volunteerSkills,
            UserAccountRepository users,
            HospitalService hospitalService,
            AedDeviceRepository aeds,
            AmbulanceRepository ambulances,
            MedicalHandoverRepository handovers,
            DispatchProperties dispatchProperties
    ) {
        this(incidents, responses, volunteerProfiles, certifications, volunteerSkills, users,
                hospitalService, aeds, ambulances, handovers, dispatchProperties,
                null, null, null, null, null);
    }

    @Autowired
    public MapService(
            IncidentRepository incidents,
            EmergencyResponseRepository responses,
            VolunteerProfileRepository volunteerProfiles,
            VolunteerCertificationRepository certifications,
            VolunteerSkillRepository volunteerSkills,
            UserAccountRepository users,
            HospitalService hospitalService,
            AedDeviceRepository aeds,
            AmbulanceRepository ambulances,
            MedicalHandoverRepository handovers,
            DispatchProperties dispatchProperties,
            PharmacyRepository pharmacies,
            BloodBankRepository bloodBanks,
            LaboratoryRepository laboratories,
            MedicalProviderRepository medicalProviders,
            StreetRoutingClient routingClient
    ) {
        this.incidents = incidents;
        this.responses = responses;
        this.volunteerProfiles = volunteerProfiles;
        this.certifications = certifications;
        this.volunteerSkills = volunteerSkills;
        this.users = users;
        this.hospitalService = hospitalService;
        this.aeds = aeds;
        this.ambulances = ambulances;
        this.handovers = handovers;
        this.dispatchProperties = dispatchProperties;
        this.pharmacies = pharmacies;
        this.bloodBanks = bloodBanks;
        this.laboratories = laboratories;
        this.medicalProviders = medicalProviders;
        this.routingClient = routingClient;
    }

    public record MapFilterRequest(
            List<String> priority,
            List<String> status,
            List<String> emergencyType,
            boolean includeIncidents,
            boolean includeResponders,
            boolean includeHospitals,
            boolean includeAeds,
            boolean includeAmbulances,
            Double lat,
            Double lon,
            Double radiusKm,
            boolean includePharmacies,
            boolean includeBloodBanks,
            boolean includeLaboratories,
            boolean includeProviders,
            boolean includeRoutes
    ) {
        public MapFilterRequest(
                List<String> priority,
                List<String> status,
                List<String> emergencyType,
                boolean includeIncidents,
                boolean includeResponders,
                boolean includeHospitals,
                boolean includeAeds,
                boolean includeAmbulances,
                Double lat,
                Double lon,
                Double radiusKm
        ) {
            this(priority, status, emergencyType, includeIncidents, includeResponders, includeHospitals,
                    includeAeds, includeAmbulances, lat, lon, radiusKm, false, false, false, false, false);
        }
    }

    @Transactional(readOnly = true)
    public MapDtos.MapFeedResponse getFeed(UUID actorId, Set<String> authorities, MapFilterRequest filter) {
        validateLocationFilter(filter.lat(), filter.lon(), filter.radiusKm());
        Double effectiveRadiusKm = filter.lat() != null ? (filter.radiusKm() != null ? filter.radiusKm() : 25.0) : null;

        Set<String> priorityFilter = normalizeCodeFilter(filter.priority(), VALID_PRIORITIES, "priority");
        Set<IncidentStatus> statusFilter = normalizeStatusFilter(filter.status());
        Set<String> emergencyTypeFilter = normalizeCodeFilter(filter.emergencyType(), VALID_EMERGENCY_TYPES, "emergencyType");

        String roleScope = resolveRoleScope(authorities);

        List<Incident> scopedIncidents = scopeIncidents(
                actorId, roleScope, statusFilter, priorityFilter, emergencyTypeFilter,
                filter.lat(), filter.lon(), effectiveRadiusKm
        );

        List<MapDtos.MapIncidentMarker> incidentMarkers = filter.includeIncidents()
                ? toIncidentMarkers(scopedIncidents)
                : List.of();

        List<MapDtos.MapResponderMarker> responderMarkers = filter.includeResponders()
                ? scopeResponders(actorId, roleScope, filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<HospitalDtos.HospitalResponse> hospitalList = (filter.includeHospitals() || filter.includeRoutes())
                ? filterHospitals(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<ResourceDtos.AedResponse> aedList = filter.includeAeds()
                ? filterAeds(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<ResourceDtos.AmbulanceResponse> ambulanceList =
                (filter.includeAmbulances() && canViewAmbulances(roleScope))
                        ? filterAmbulances(filter.lat(), filter.lon(), effectiveRadiusKm)
                        : List.of();

        List<MapDtos.MapPharmacyMarker> pharmacyList = filter.includePharmacies()
                ? filterPharmacies(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<MapDtos.MapBloodBankMarker> bloodBankList = filter.includeBloodBanks()
                ? filterBloodBanks(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<MapDtos.MapLaboratoryMarker> labList = filter.includeLaboratories()
                ? filterLaboratories(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<MapDtos.MapProviderMarker> providerList = filter.includeProviders()
                ? filterProviders(filter.lat(), filter.lon(), effectiveRadiusKm)
                : List.of();

        List<MapDtos.MapActiveRoute> routeList = filter.includeRoutes()
                ? buildActiveRoutes(scopedIncidents, hospitalList)
                : List.of();

        return new MapDtos.MapFeedResponse(
                PROTOTYPE_DISCLAIMER,
                Instant.now(),
                roleScope,
                incidentMarkers,
                responderMarkers,
                filter.includeHospitals() ? hospitalList : List.of(),
                aedList,
                ambulanceList,
                pharmacyList,
                bloodBankList,
                labList,
                providerList,
                routeList
        );
    }

    public MapDtos.MapRouteResponse getRoute(Double fromLat, Double fromLon, Double toLat, Double toLon, String profile) {
        if (fromLat == null || fromLon == null || toLat == null || toLon == null
                || !Double.isFinite(fromLat) || !Double.isFinite(fromLon)
                || !Double.isFinite(toLat) || !Double.isFinite(toLon)
                || fromLat < -90.0 || fromLat > 90.0 || toLat < -90.0 || toLat > 90.0
                || fromLon < -180.0 || fromLon > 180.0 || toLon < -180.0 || toLon > 180.0) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_COORDINATES",
                    "fromLat/toLat must be in [-90, 90] and fromLon/toLon must be in [-180, 180]");
        }
        String normalizedProfile = profile == null || profile.isBlank()
                ? "driving"
                : profile.trim().toLowerCase(Locale.ROOT);
        if (!VALID_ROUTE_PROFILES.contains(normalizedProfile)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_ROUTE_PROFILE",
                    "Route profile must be one of: driving, walking, cycling");
        }
        if (routingClient != null) {
            return routingClient.computeRoute(fromLat, fromLon, toLat, toLon, normalizedProfile);
        }
        return OsrmRoutingClient.haversineFallback(fromLat, fromLon, toLat, toLon, normalizedProfile);
    }

    private List<MapDtos.MapActiveRoute> buildActiveRoutes(
            List<Incident> scopedIncidents,
            List<HospitalDtos.HospitalResponse> hospitalList
    ) {
        if (scopedIncidents == null || scopedIncidents.isEmpty()) {
            return List.of();
        }
        Map<String, HospitalDtos.HospitalResponse> hospById = new HashMap<>();
        if (hospitalList != null) {
            for (HospitalDtos.HospitalResponse h : hospitalList) {
                if (h.id() != null) hospById.put(h.id(), h);
            }
        }
        Set<UUID> ambulanceIds = scopedIncidents.stream()
                .map(Incident::getAssignedAmbulanceId)
                .filter(Objects::nonNull)
                .collect(Collectors.toSet());
        Map<UUID, Ambulance> ambById = new HashMap<>();
        if (!ambulanceIds.isEmpty()) {
            ambulances.findAllById(ambulanceIds).forEach(a -> ambById.put(a.getId(), a));
        }

        List<MapDtos.MapActiveRoute> routes = new ArrayList<>();
        for (Incident inc : scopedIncidents) {
            if (inc.getId() == null || inc.getStatus().isTerminal()) continue;

            if (inc.getAssignedAmbulanceId() != null) {
                Ambulance amb = ambById.get(inc.getAssignedAmbulanceId());
                if (amb != null && amb.getLatitude() != null && amb.getLongitude() != null) {
                    MapDtos.MapRouteResponse seg = OsrmRoutingClient.haversineFallback(
                            amb.getLatitude(), amb.getLongitude(), inc.getLatitude(), inc.getLongitude(), "driving");
                    routes.add(new MapDtos.MapActiveRoute(
                            inc.getId().toString(),
                            "AMBULANCE_TO_INCIDENT",
                            amb.getCallSign() + " -> Incident",
                            seg.coordinates(),
                            seg.distanceMeters(),
                            seg.estimatedDurationSeconds(),
                            seg.providerMode()
                    ));
                }
            }

            if (inc.getAssignedHospitalId() != null) {
                HospitalDtos.HospitalResponse hosp = hospById.get(inc.getAssignedHospitalId().toString());
                if (hosp != null) {
                    MapDtos.MapRouteResponse seg = OsrmRoutingClient.haversineFallback(
                            inc.getLatitude(), inc.getLongitude(), hosp.latitude(), hosp.longitude(), "driving");
                    routes.add(new MapDtos.MapActiveRoute(
                            inc.getId().toString(),
                            "INCIDENT_TO_HOSPITAL",
                            "Incident -> " + hosp.name(),
                            seg.coordinates(),
                            seg.distanceMeters(),
                            seg.estimatedDurationSeconds(),
                            seg.providerMode()
                    ));
                }
            }
        }
        return routes;
    }

    private List<MapDtos.MapPharmacyMarker> filterPharmacies(Double lat, Double lon, Double radiusKm) {
        if (pharmacies == null) return List.of();
        return pharmacies.findByVerifiedTrueOrderByNameAsc().stream()
                .filter(p -> withinRadius(lat, lon, radiusKm, p.getLatitude(), p.getLongitude()))
                .map(p -> new MapDtos.MapPharmacyMarker(
                        p.getId().toString(),
                        p.getName(),
                        p.getAddress(),
                        p.getLatitude(),
                        p.getLongitude(),
                        p.getPhone(),
                        p.getOpeningHours(),
                        p.isEmergencySuppliesAvailable(),
                        distanceKmOrNull(lat, lon, p.getLatitude(), p.getLongitude())
                ))
                .toList();
    }

    private List<MapDtos.MapBloodBankMarker> filterBloodBanks(Double lat, Double lon, Double radiusKm) {
        if (bloodBanks == null) return List.of();
        return bloodBanks.findByVerifiedTrueOrderByNameAsc().stream()
                .filter(b -> withinRadius(lat, lon, radiusKm, b.getLatitude(), b.getLongitude()))
                .map(b -> new MapDtos.MapBloodBankMarker(
                        b.getId().toString(),
                        b.getName(),
                        b.getAddress(),
                        b.getLatitude(),
                        b.getLongitude(),
                        b.getPhone(),
                        distanceKmOrNull(lat, lon, b.getLatitude(), b.getLongitude())
                ))
                .toList();
    }

    private List<MapDtos.MapLaboratoryMarker> filterLaboratories(Double lat, Double lon, Double radiusKm) {
        if (laboratories == null) return List.of();
        return laboratories.findByVerifiedTrueOrderByNameAsc().stream()
                .filter(l -> withinRadius(lat, lon, radiusKm, l.getLatitude(), l.getLongitude()))
                .map(l -> new MapDtos.MapLaboratoryMarker(
                        l.getId().toString(),
                        l.getName(),
                        l.getAddress(),
                        l.getLatitude(),
                        l.getLongitude(),
                        l.getPhone(),
                        distanceKmOrNull(lat, lon, l.getLatitude(), l.getLongitude())
                ))
                .toList();
    }

    private List<MapDtos.MapProviderMarker> filterProviders(Double lat, Double lon, Double radiusKm) {
        if (medicalProviders == null) return List.of();
        return medicalProviders.findByVerifiedTrueOrderByNameAsc().stream()
                .filter(p -> withinRadius(lat, lon, radiusKm, p.getLatitude(), p.getLongitude()))
                .map(p -> new MapDtos.MapProviderMarker(
                        p.getId().toString(),
                        p.getName(),
                        p.getProviderType(),
                        p.getSpecialty(),
                        p.getAddress(),
                        p.getLatitude(),
                        p.getLongitude(),
                        p.getPhone(),
                        p.isTelemedicineEnabled(),
                        p.isOnDuty(),
                        distanceKmOrNull(lat, lon, p.getLatitude(), p.getLongitude())
                ))
                .toList();
    }

    private Double distanceKmOrNull(Double refLat, Double refLon, double targetLat, double targetLon) {
        if (refLat == null || refLon == null) return null;
        return round2(SmartDispatchService.haversineKm(refLat, refLon, targetLat, targetLon));
    }

    private void validateLocationFilter(Double lat, Double lon, Double radiusKm) {
        if ((lat == null) != (lon == null)) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_LOCATION_FILTER",
                    "Both lat and lon must be provided together");
        }
        if (radiusKm != null && lat == null) {
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_LOCATION_FILTER",
                    "radiusKm requires both lat and lon");
        }
        if (lat != null) {
            if (!Double.isFinite(lat) || !Double.isFinite(lon)
                    || lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_LOCATION_FILTER",
                        "lat must be in [-90, 90] and lon must be in [-180, 180]");
            }
        }
        if (radiusKm != null) {
            if (!Double.isFinite(radiusKm) || radiusKm <= 0.0 || radiusKm > 500.0) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_LOCATION_FILTER",
                        "radiusKm must be greater than 0 and at most 500");
            }
        }
    }

    private Set<String> normalizeCodeFilter(List<String> rawValues, Set<String> allowed, String paramName) {
        List<String> tokens = splitTokens(rawValues);
        if (tokens.isEmpty()) {
            return Set.of();
        }
        Set<String> normalized = new HashSet<>();
        for (String token : tokens) {
            String upper = token.toUpperCase(Locale.ROOT);
            if (!allowed.contains(upper)) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_MAP_FILTER",
                        "Unsupported " + paramName + " filter value: " + token);
            }
            normalized.add(upper);
        }
        return normalized;
    }

    private Set<IncidentStatus> normalizeStatusFilter(List<String> rawValues) {
        List<String> tokens = splitTokens(rawValues);
        if (tokens.isEmpty()) {
            return Arrays.stream(IncidentStatus.values())
                    .filter(s -> !s.isTerminal())
                    .collect(Collectors.toSet());
        }
        Set<IncidentStatus> normalized = new HashSet<>();
        for (String token : tokens) {
            try {
                normalized.add(IncidentStatus.valueOf(token.toUpperCase(Locale.ROOT)));
            } catch (IllegalArgumentException ex) {
                throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_MAP_FILTER",
                        "Unsupported status filter value: " + token);
            }
        }
        return normalized;
    }

    private List<String> splitTokens(List<String> rawValues) {
        if (rawValues == null || rawValues.isEmpty()) {
            return List.of();
        }
        List<String> tokens = new ArrayList<>();
        for (String raw : rawValues) {
            if (raw == null) {
                continue;
            }
            for (String part : raw.split(",")) {
                String trimmed = part.trim();
                if (!trimmed.isEmpty()) {
                    tokens.add(trimmed);
                }
            }
        }
        return tokens;
    }

    private String resolveRoleScope(Set<String> authorities) {
        if (authorities == null || authorities.isEmpty()) {
            return "USER";
        }
        if (authorities.contains("ROLE_ADMIN") || authorities.contains("ROLE_EMS")) {
            return "EMS_ADMIN";
        }
        if (authorities.contains("ROLE_VOLUNTEER")) {
            return "VOLUNTEER";
        }
        if (authorities.contains("ROLE_HOSPITAL")) {
            return "HOSPITAL";
        }
        if (authorities.contains("ROLE_PHARMACIST")
                || authorities.contains("ROLE_LAB_STAFF")
                || authorities.contains("ROLE_BLOOD_BANK_STAFF")
                || authorities.contains("ROLE_DOCTOR")) {
            return "HEALTHCARE";
        }
        return "USER";
    }

    private boolean canViewAmbulances(String roleScope) {
        return "EMS_ADMIN".equals(roleScope) || "VOLUNTEER".equals(roleScope) || "HOSPITAL".equals(roleScope);
    }

    private List<Incident> scopeIncidents(
            UUID actorId,
            String roleScope,
            Set<IncidentStatus> statusFilter,
            Set<String> priorityFilter,
            Set<String> emergencyTypeFilter,
            Double lat,
            Double lon,
            Double radiusKm
    ) {
        List<Incident> candidates = switch (roleScope) {
            case "EMS_ADMIN" -> incidents.findByStatusInOrderByCreatedAtDesc(statusFilter);
            case "VOLUNTEER" -> scopeVolunteerIncidents(actorId, statusFilter, radiusKm);
            case "HOSPITAL" -> scopeHospitalIncidents(actorId, statusFilter);
            default -> incidents.findByReporterIdOrderByCreatedAtDesc(actorId).stream()
                    .filter(i -> statusFilter.contains(i.getStatus()))
                    .toList();
        };

        return candidates.stream()
                .filter(i -> priorityFilter.isEmpty() || priorityFilter.contains(i.getPriority().toUpperCase(Locale.ROOT)))
                .filter(i -> emergencyTypeFilter.isEmpty()
                        || emergencyTypeFilter.contains(i.getEmergencyType().getCode().toUpperCase(Locale.ROOT)))
                .filter(i -> withinRadius(lat, lon, radiusKm, i.getLatitude(), i.getLongitude()))
                .toList();
    }

    private List<Incident> scopeVolunteerIncidents(UUID actorId, Set<IncidentStatus> statusFilter, Double requestedRadiusKm) {
        VolunteerProfile profile = volunteerProfiles.findById(actorId).orElse(null);
        boolean eligible = profile != null
                && profile.isVerified()
                && profile.isAvailable()
                && profile.getLatitude() != null
                && profile.getLongitude() != null
                && certifications.hasValidCertification(actorId, Instant.now());

        Optional<EmergencyResponse> activeMission = responses
                .findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(actorId, ACTIVE_MISSION_STATUSES);
        UUID activeMissionIncidentId = activeMission.map(EmergencyResponse::getIncidentId).orElse(null);

        if (!eligible) {
            Map<UUID, Incident> allowed = new LinkedHashMap<>();
            if (activeMissionIncidentId != null) {
                incidents.findById(activeMissionIncidentId)
                        .filter(i -> statusFilter.contains(i.getStatus()))
                        .ifPresent(i -> allowed.put(i.getId(), i));
            }
            incidents.findByReporterIdOrderByCreatedAtDesc(actorId).stream()
                    .filter(i -> statusFilter.contains(i.getStatus()))
                    .forEach(i -> allowed.putIfAbsent(i.getId(), i));
            return new ArrayList<>(allowed.values());
        }

        Set<String> mySkills = Set.copyOf(volunteerSkills.findSkillCodes(actorId));
        double maxRadius = dispatchProperties.maximumRadiusKm();
        double effectiveDispatchRadius = requestedRadiusKm != null ? Math.min(requestedRadiusKm, maxRadius) : maxRadius;

        List<Incident> allMatchingStatus = incidents.findByStatusInOrderByCreatedAtDesc(statusFilter);
        List<Incident> result = new ArrayList<>();
        for (Incident inc : allMatchingStatus) {
            boolean isOwnMission = inc.getId() != null && inc.getId().equals(activeMissionIncidentId);
            boolean isReporter = actorId.equals(inc.getReporterId());
            boolean isDispatchableStatus = inc.getStatus() == IncidentStatus.SEARCHING
                    || inc.getStatus() == IncidentStatus.RESPONDER_ASSIGNED;
            boolean matchesSkill = mySkills.containsAll(
                    SmartDispatchService.requiredSkillsFor(inc.getEmergencyType().getCode()));
            boolean withinVolunteerRange = SmartDispatchService.haversineKm(
                    profile.getLatitude(), profile.getLongitude(), inc.getLatitude(), inc.getLongitude()) <= effectiveDispatchRadius;

            if (isOwnMission || isReporter || (isDispatchableStatus && matchesSkill && withinVolunteerRange)) {
                result.add(inc);
            }
        }
        return result;
    }

    private List<Incident> scopeHospitalIncidents(UUID actorId, Set<IncidentStatus> statusFilter) {
        Set<UUID> handedOverIncidentIds = handovers.findDistinctIncidentIds();

        return incidents.findByStatusInOrderByCreatedAtDesc(statusFilter).stream()
                .filter(inc -> inc.getStatus() == IncidentStatus.HOSPITAL_SELECTED
                        || inc.getStatus() == IncidentStatus.AT_HOSPITAL
                        || (inc.getId() != null && handedOverIncidentIds.contains(inc.getId()))
                        || actorId.equals(inc.getReporterId()))
                .toList();
    }

    private List<MapDtos.MapIncidentMarker> toIncidentMarkers(List<Incident> scopedIncidents) {
        if (scopedIncidents.isEmpty()) {
            return List.of();
        }
        List<UUID> incidentIds = scopedIncidents.stream()
                .map(Incident::getId)
                .filter(id -> id != null)
                .toList();
        Map<UUID, Integer> responderCounts = new HashMap<>();
        if (!incidentIds.isEmpty()) {
            for (Object[] row : responses.countByIncidentIdsAndResponseStatusIn(incidentIds, ACTIVE_MISSION_STATUSES)) {
                if (row != null && row.length >= 2 && row[0] != null && row[1] != null) {
                    UUID incId = row[0] instanceof UUID u ? u : UUID.fromString(row[0].toString());
                    int cnt = ((Number) row[1]).intValue();
                    responderCounts.put(incId, cnt);
                }
            }
        }
        return scopedIncidents.stream().map(inc -> {
            String triagePriority = inc.getTriageTag() != null ? inc.getTriageTag() : inc.getPriority();
            String notes = inc.getNotes();
            String notesSummary = notes == null ? null : (notes.length() <= 160 ? notes : notes.substring(0, 157) + "...");
            return new MapDtos.MapIncidentMarker(
                    inc.getId() != null ? inc.getId().toString() : null,
                    inc.getEmergencyType().getCode(),
                    inc.getPriority(),
                    inc.getStatus().name(),
                    inc.getLatitude(),
                    inc.getLongitude(),
                    inc.getCreatedAt(),
                    responderCounts.getOrDefault(inc.getId(), 0),
                    triagePriority,
                    notesSummary
            );
        }).toList();
    }

    private List<MapDtos.MapResponderMarker> scopeResponders(
            UUID actorId,
            String roleScope,
            Double lat,
            Double lon,
            Double radiusKm
    ) {
        return switch (roleScope) {
            case "EMS_ADMIN" -> buildEmsAdminResponders(lat, lon, radiusKm);
            case "VOLUNTEER" -> buildOwnVolunteerMarker(actorId, lat, lon, radiusKm);
            case "USER" -> buildReporterAssignedResponders(actorId, lat, lon, radiusKm);
            default -> List.of();
        };
    }

    private List<MapDtos.MapResponderMarker> buildEmsAdminResponders(Double lat, Double lon, Double radiusKm) {
        Map<UUID, VolunteerProfile> profileMap = new LinkedHashMap<>();
        for (VolunteerProfile vp : volunteerProfiles.findByAvailableTrueAndVerifiedTrue()) {
            profileMap.put(vp.getUserId(), vp);
        }
        List<EmergencyResponse> activeMissions = responses.findAllByResponseStatusIn(ACTIVE_MISSION_STATUSES);
        Map<UUID, EmergencyResponse> missionByVolunteer = new HashMap<>();
        Set<UUID> missingProfileIds = new HashSet<>();
        for (EmergencyResponse er : activeMissions) {
            missionByVolunteer.putIfAbsent(er.getVolunteerId(), er);
            if (!profileMap.containsKey(er.getVolunteerId())) {
                missingProfileIds.add(er.getVolunteerId());
            }
        }
        if (!missingProfileIds.isEmpty()) {
            volunteerProfiles.findAllById(missingProfileIds).forEach(vp -> profileMap.put(vp.getUserId(), vp));
        }

        List<VolunteerProfile> locatedProfiles = profileMap.values().stream()
                .filter(vp -> vp.getLatitude() != null && vp.getLongitude() != null)
                .filter(vp -> withinRadius(lat, lon, radiusKm, vp.getLatitude(), vp.getLongitude()))
                .toList();

        return buildResponderMarkers(locatedProfiles, missionByVolunteer, lat, lon);
    }

    private List<MapDtos.MapResponderMarker> buildOwnVolunteerMarker(UUID actorId, Double lat, Double lon, Double radiusKm) {
        VolunteerProfile self = volunteerProfiles.findById(actorId).orElse(null);
        if (self == null || self.getLatitude() == null || self.getLongitude() == null) {
            return List.of();
        }
        if (!withinRadius(lat, lon, radiusKm, self.getLatitude(), self.getLongitude())) {
            return List.of();
        }
        Map<UUID, EmergencyResponse> missionMap = new HashMap<>();
        responses.findFirstByVolunteerIdAndResponseStatusInOrderByCreatedAtDesc(actorId, ACTIVE_MISSION_STATUSES)
                .ifPresent(er -> missionMap.put(actorId, er));
        return buildResponderMarkers(List.of(self), missionMap, lat, lon);
    }

    private List<MapDtos.MapResponderMarker> buildReporterAssignedResponders(UUID actorId, Double lat, Double lon, Double radiusKm) {
        List<UUID> ownActiveIncidentIds = incidents.findByReporterIdOrderByCreatedAtDesc(actorId).stream()
                .filter(inc -> !inc.getStatus().isTerminal() && inc.getId() != null)
                .map(Incident::getId)
                .toList();
        if (ownActiveIncidentIds.isEmpty()) {
            return List.of();
        }
        List<EmergencyResponse> assigned = responses.findAllByIncidentIdIn(ownActiveIncidentIds).stream()
                .filter(er -> er.getResponseStatus().isActive())
                .toList();
        if (assigned.isEmpty()) {
            return List.of();
        }
        Map<UUID, EmergencyResponse> missionByVolunteer = new HashMap<>();
        for (EmergencyResponse er : assigned) {
            missionByVolunteer.putIfAbsent(er.getVolunteerId(), er);
        }
        List<VolunteerProfile> locatedProfiles = new ArrayList<>();
        volunteerProfiles.findAllById(missionByVolunteer.keySet()).forEach(vp -> {
            if (vp.getLatitude() != null && vp.getLongitude() != null
                    && withinRadius(lat, lon, radiusKm, vp.getLatitude(), vp.getLongitude())) {
                locatedProfiles.add(vp);
            }
        });
        return buildResponderMarkers(locatedProfiles, missionByVolunteer, lat, lon);
    }

    private List<MapDtos.MapResponderMarker> buildResponderMarkers(
            List<VolunteerProfile> locatedProfiles,
            Map<UUID, EmergencyResponse> missionByVolunteer,
            Double refLat,
            Double refLon
    ) {
        if (locatedProfiles.isEmpty()) {
            return List.of();
        }
        Set<UUID> volunteerIds = locatedProfiles.stream().map(VolunteerProfile::getUserId).collect(Collectors.toSet());
        Map<UUID, UserAccount> userMap = new HashMap<>();
        users.findAllById(volunteerIds).forEach(u -> userMap.put(u.getId(), u));
        Map<UUID, List<String>> skillMap = groupSkills(volunteerSkills.findSkillCodesByVolunteerIds(volunteerIds));

        return locatedProfiles.stream().map(vp -> {
            UserAccount ua = userMap.get(vp.getUserId());
            String displayName = ua != null ? ua.getDisplayName() : "Verified Volunteer";
            EmergencyResponse er = missionByVolunteer.get(vp.getUserId());
            Double distanceKm = (refLat != null && refLon != null)
                    ? round2(SmartDispatchService.haversineKm(refLat, refLon, vp.getLatitude(), vp.getLongitude()))
                    : null;
            return new MapDtos.MapResponderMarker(
                    vp.getUserId().toString(),
                    displayName,
                    vp.getLatitude(),
                    vp.getLongitude(),
                    vp.isAvailable(),
                    er != null && er.getIncidentId() != null ? er.getIncidentId().toString() : null,
                    er != null ? er.getTaskType() : null,
                    distanceKm,
                    skillMap.getOrDefault(vp.getUserId(), List.of())
            );
        }).toList();
    }

    private Map<UUID, List<String>> groupSkills(Collection<Object[]> rows) {
        Map<UUID, List<String>> result = new HashMap<>();
        if (rows == null) {
            return result;
        }
        for (Object[] row : rows) {
            if (row == null || row.length < 2 || row[0] == null || row[1] == null) {
                continue;
            }
            UUID volunteerId = row[0] instanceof UUID u ? u : UUID.fromString(row[0].toString());
            result.computeIfAbsent(volunteerId, ignored -> new ArrayList<>()).add(row[1].toString());
        }
        return result;
    }

    private List<HospitalDtos.HospitalResponse> filterHospitals(Double lat, Double lon, Double radiusKm) {
        return hospitalService.listVerifiedHospitals().stream()
                .filter(h -> withinRadius(lat, lon, radiusKm, h.latitude(), h.longitude()))
                .toList();
    }

    private List<ResourceDtos.AedResponse> filterAeds(Double lat, Double lon, Double radiusKm) {
        return aeds.findByVerifiedTrue().stream()
                .filter(aed -> withinRadius(lat, lon, radiusKm, aed.getLatitude(), aed.getLongitude()))
                .map(aed -> {
                    Double distanceMeters = (lat != null && lon != null)
                            ? round2(SmartDispatchService.haversineKm(lat, lon, aed.getLatitude(), aed.getLongitude()) * 1000.0)
                            : null;
                    return new ResourceDtos.AedResponse(
                            aed.getId(),
                            aed.getLabel(),
                            aed.getResourceType(),
                            aed.getLatitude(),
                            aed.getLongitude(),
                            aed.getAvailabilityStatus(),
                            aed.isVerified(),
                            aed.getUpdatedAt(),
                            distanceMeters
                    );
                })
                .toList();
    }

    private List<ResourceDtos.AmbulanceResponse> filterAmbulances(Double lat, Double lon, Double radiusKm) {
        return ambulances.findAll().stream()
                .filter(amb -> radiusKm == null || (amb.getLatitude() != null && amb.getLongitude() != null
                        && withinRadius(lat, lon, radiusKm, amb.getLatitude(), amb.getLongitude())))
                .map(amb -> new ResourceDtos.AmbulanceResponse(
                        amb.getId(),
                        amb.getCallSign(),
                        amb.getStatus(),
                        amb.getLatitude(),
                        amb.getLongitude(),
                        amb.getUpdatedAt()
                ))
                .toList();
    }

    private boolean withinRadius(Double refLat, Double refLon, Double radiusKm, double targetLat, double targetLon) {
        if (refLat == null || refLon == null || radiusKm == null) {
            return true;
        }
        return SmartDispatchService.haversineKm(refLat, refLon, targetLat, targetLon) <= radiusKm;
    }

    private double round2(double value) {
        return Math.round(value * 100.0) / 100.0;
    }
}
