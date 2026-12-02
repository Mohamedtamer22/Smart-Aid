package com.smartaid.platform.smarter;

import com.smartaid.platform.exception.ApiException;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class HospitalService {
    private final HospitalRepository hospitals;
    private final HospitalCapabilityRepository capabilities;

    public HospitalService(HospitalRepository hospitals, HospitalCapabilityRepository capabilities) {
        this.hospitals = hospitals;
        this.capabilities = capabilities;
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

    @Transactional(readOnly = true)
    public List<HospitalDtos.HospitalResponse> enrichAll(List<Hospital> list) {
        if (list == null || list.isEmpty()) {
            return List.of();
        }
        List<UUID> hospitalIds = list.stream()
                .map(Hospital::getId)
                .filter(id -> id != null)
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
                h.getUpdatedAt()
        );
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
