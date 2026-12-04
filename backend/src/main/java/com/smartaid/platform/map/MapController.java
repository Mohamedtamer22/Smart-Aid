package com.smartaid.platform.map;

import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/map")
public class MapController {
    private final MapService mapService;

    public MapController(MapService mapService) {
        this.mapService = mapService;
    }

    @GetMapping("/feed")
    @PreAuthorize("isAuthenticated()")
    public MapDtos.MapFeedResponse feed(
            @RequestParam(required = false) List<String> priority,
            @RequestParam(required = false) List<String> status,
            @RequestParam(required = false) List<String> emergencyType,
            @RequestParam(defaultValue = "true") boolean includeIncidents,
            @RequestParam(defaultValue = "true") boolean includeResponders,
            @RequestParam(defaultValue = "true") boolean includeHospitals,
            @RequestParam(defaultValue = "false") boolean includeAeds,
            @RequestParam(defaultValue = "false") boolean includeAmbulances,
            @RequestParam(defaultValue = "false") boolean includePharmacies,
            @RequestParam(defaultValue = "false") boolean includeBloodBanks,
            @RequestParam(defaultValue = "false") boolean includeLaboratories,
            @RequestParam(defaultValue = "false") boolean includeProviders,
            @RequestParam(defaultValue = "false") boolean includeRoutes,
            @RequestParam(required = false) Double lat,
            @RequestParam(required = false) Double lon,
            @RequestParam(required = false) Double radiusKm,
            Authentication authentication
    ) {
        UUID actorId = (UUID) authentication.getPrincipal();
        Set<String> authorities = authentication.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .collect(Collectors.toSet());
        MapService.MapFilterRequest filter = new MapService.MapFilterRequest(
                priority, status, emergencyType,
                includeIncidents, includeResponders, includeHospitals, includeAeds, includeAmbulances,
                lat, lon, radiusKm,
                includePharmacies, includeBloodBanks, includeLaboratories, includeProviders, includeRoutes
        );
        return mapService.getFeed(actorId, authorities, filter);
    }

    @GetMapping("/route")
    @PreAuthorize("isAuthenticated()")
    public MapDtos.MapRouteResponse route(
            @RequestParam Double fromLat,
            @RequestParam Double fromLon,
            @RequestParam Double toLat,
            @RequestParam Double toLon,
            @RequestParam(defaultValue = "driving") String profile
    ) {
        return mapService.getRoute(fromLat, fromLon, toLat, toLon, profile);
    }
}
