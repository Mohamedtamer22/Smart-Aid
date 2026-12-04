package com.smartaid.platform.map;

import com.smartaid.platform.resource.ResourceDtos;
import com.smartaid.platform.smarter.HospitalDtos;
import java.time.Instant;
import java.util.List;

public final class MapDtos {
    private MapDtos() { }

    public record MapIncidentMarker(
            String id,
            String emergencyType,
            String priority,
            String status,
            double latitude,
            double longitude,
            Instant createdAt,
            int assignedResponderCount,
            String triagePriority,
            String notesSummary
    ) { }

    public record MapResponderMarker(
            String volunteerId,
            String displayName,
            Double latitude,
            Double longitude,
            boolean available,
            String activeMissionId,
            String taskType,
            Double distanceKm,
            List<String> skills
    ) { }

    public record MapPharmacyMarker(
            String id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            String openingHours,
            boolean emergencySuppliesAvailable,
            Double distanceKm
    ) { }

    public record MapBloodBankMarker(
            String id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            Double distanceKm
    ) { }

    public record MapLaboratoryMarker(
            String id,
            String name,
            String address,
            double latitude,
            double longitude,
            String phone,
            Double distanceKm
    ) { }

    public record MapProviderMarker(
            String id,
            String name,
            String providerType,
            String specialty,
            String address,
            double latitude,
            double longitude,
            String phone,
            boolean telemedicineEnabled,
            boolean onDuty,
            Double distanceKm
    ) { }

    public record MapActiveRoute(
            String incidentId,
            String routeType,
            String label,
            List<List<Double>> coordinates,
            double distanceMeters,
            int estimatedDurationSeconds,
            String providerMode
    ) { }

    public record MapRouteResponse(
            List<List<Double>> coordinates,
            double distanceMeters,
            int estimatedDurationSeconds,
            String providerMode,
            String attribution,
            String disclaimer
    ) { }

    public record MapFeedResponse(
            String prototypeDisclaimer,
            Instant generatedAt,
            String roleScope,
            List<MapIncidentMarker> incidents,
            List<MapResponderMarker> responders,
            List<HospitalDtos.HospitalResponse> hospitals,
            List<ResourceDtos.AedResponse> aeds,
            List<ResourceDtos.AmbulanceResponse> ambulances,
            List<MapPharmacyMarker> pharmacies,
            List<MapBloodBankMarker> bloodBanks,
            List<MapLaboratoryMarker> laboratories,
            List<MapProviderMarker> medicalProviders,
            List<MapActiveRoute> routes
    ) {
        public MapFeedResponse(
                String prototypeDisclaimer,
                Instant generatedAt,
                String roleScope,
                List<MapIncidentMarker> incidents,
                List<MapResponderMarker> responders,
                List<HospitalDtos.HospitalResponse> hospitals,
                List<ResourceDtos.AedResponse> aeds,
                List<ResourceDtos.AmbulanceResponse> ambulances
        ) {
            this(prototypeDisclaimer, generatedAt, roleScope, incidents, responders, hospitals, aeds, ambulances,
                    List.of(), List.of(), List.of(), List.of(), List.of());
        }
    }
}
