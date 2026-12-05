package com.smartaid.platform.map;

public interface StreetRoutingClient {
    MapDtos.MapRouteResponse computeRoute(double fromLat, double fromLon, double toLat, double toLon, String profile);
}
