package com.smartaid.platform.map;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.smartaid.platform.config.RoutingProperties;
import com.smartaid.platform.volunteer.SmartDispatchService;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

@Component
public class OsrmRoutingClient implements StreetRoutingClient {
    private static final Logger log = LoggerFactory.getLogger(OsrmRoutingClient.class);

    public static final String OSRM_ATTRIBUTION =
            "Street geometry provided by OpenStreetMap / public OSRM routing server (no live traffic telemetry).";
    public static final String FALLBACK_ATTRIBUTION =
            "Straight-line Haversine fallback geometry (OSRM public router unavailable or disabled).";
    public static final String ROUTE_DISCLAIMER =
            "Prototype routing estimate only (uses 39 km/h driving heuristic on Haversine fallback). Does NOT include live traffic telemetry or guarantee arrival ETA.";

    private final RoutingProperties properties;
    private final ObjectMapper objectMapper;
    private final HttpClient httpClient;

    public OsrmRoutingClient(RoutingProperties properties, ObjectMapper objectMapper) {
        this.properties = properties != null ? properties : new RoutingProperties(true, null, 2500);
        this.objectMapper = objectMapper != null ? objectMapper : new ObjectMapper();
        int timeoutMs = this.properties.effectiveTimeoutMs();
        this.httpClient = HttpClient.newBuilder()
                .connectTimeout(Duration.ofMillis(timeoutMs))
                .build();
    }

    @Override
    public MapDtos.MapRouteResponse computeRoute(double fromLat, double fromLon, double toLat, double toLon, String profile) {
        String normalizedProfile = normalizeProfile(profile);
        if (properties.isOsrmEnabled()) {
            try {
                MapDtos.MapRouteResponse osrmResult = queryOsrm(fromLat, fromLon, toLat, toLon, normalizedProfile);
                if (osrmResult != null) {
                    return osrmResult;
                }
            } catch (Exception ex) {
                log.debug("OSRM lookup failed, using HAVERSINE_FALLBACK: {}", ex.getMessage());
            }
        }
        return haversineFallback(fromLat, fromLon, toLat, toLon, normalizedProfile);
    }

    private MapDtos.MapRouteResponse queryOsrm(double fromLat, double fromLon, double toLat, double toLon, String profile)
            throws Exception {
        String osrmProfile = switch (profile) {
            case "walking" -> "foot";
            case "cycling" -> "bike";
            default -> "driving";
        };
        String url = String.format(
                Locale.US,
                "%s/route/v1/%s/%.6f,%.6f;%.6f,%.6f?overview=full&geometries=geojson",
                properties.effectiveOsrmBaseUrl(),
                osrmProfile,
                fromLon,
                fromLat,
                toLon,
                toLat
        );
        HttpRequest req = HttpRequest.newBuilder(URI.create(url))
                .timeout(Duration.ofMillis(properties.effectiveTimeoutMs()))
                .header("Accept", "application/json")
                .header("User-Agent", "SmartAid-Research-Prototype/1.0")
                .GET()
                .build();

        HttpResponse<String> resp = httpClient.send(req, HttpResponse.BodyHandlers.ofString());
        if (resp.statusCode() < 200 || resp.statusCode() >= 300 || resp.body() == null || resp.body().isBlank()) {
            return null;
        }

        JsonNode root = objectMapper.readTree(resp.body());
        if (!"Ok".equalsIgnoreCase(root.path("code").asText())) {
            return null;
        }
        JsonNode routes = root.path("routes");
        if (!routes.isArray() || routes.isEmpty()) {
            return null;
        }
        JsonNode first = routes.get(0);
        JsonNode coordsNode = first.path("geometry").path("coordinates");
        if (!coordsNode.isArray() || coordsNode.size() < 2) {
            return null;
        }

        List<List<Double>> latLonCoords = new ArrayList<>(coordsNode.size());
        for (JsonNode pt : coordsNode) {
            if (pt.isArray() && pt.size() >= 2) {
                double lon = pt.get(0).asDouble();
                double lat = pt.get(1).asDouble();
                if (Double.isFinite(lat) && Double.isFinite(lon)) {
                    latLonCoords.add(List.of(lat, lon));
                }
            }
        }
        if (latLonCoords.size() < 2) {
            return null;
        }

        double distanceMeters = Math.round(first.path("distance").asDouble(0.0) * 10.0) / 10.0;
        int durationSeconds = Math.max(1, (int) Math.round(first.path("duration").asDouble(1.0)));

        return new MapDtos.MapRouteResponse(
                latLonCoords,
                distanceMeters,
                durationSeconds,
                "OSRM_PUBLIC",
                OSRM_ATTRIBUTION,
                ROUTE_DISCLAIMER
        );
    }

    public static MapDtos.MapRouteResponse haversineFallback(
            double fromLat, double fromLon, double toLat, double toLon, String profile
    ) {
        double km = SmartDispatchService.haversineKm(fromLat, fromLon, toLat, toLon);
        double distanceMeters = Math.round(km * 1000.0 * 10.0) / 10.0;
        double speedKmh = switch (normalizeProfile(profile)) {
            case "walking" -> 5.0;
            case "cycling" -> 15.0;
            default -> 39.0;
        };
        int durationSeconds = km < 0.005 ? 0 : Math.max(15, (int) Math.ceil((km / speedKmh) * 3600.0));
        return new MapDtos.MapRouteResponse(
                List.of(List.of(fromLat, fromLon), List.of(toLat, toLon)),
                distanceMeters,
                durationSeconds,
                "HAVERSINE_FALLBACK",
                FALLBACK_ATTRIBUTION,
                ROUTE_DISCLAIMER
        );
    }

    public static String normalizeProfile(String profile) {
        if (profile == null || profile.isBlank()) {
            return "driving";
        }
        return switch (profile.trim().toLowerCase(Locale.ROOT)) {
            case "driving", "car" -> "driving";
            case "walking", "foot" -> "walking";
            case "cycling", "bike" -> "cycling";
            default -> "driving";
        };
    }
}
