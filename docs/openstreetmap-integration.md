# OpenStreetMap Integration — Smart Aid Mobile

**Current map renderer:** `flutter_map`  
**Tile source:** OpenStreetMap standard raster tiles  
**Status:** Current repository implementation (replaced the previous Google Maps SDK integration)

---

## 1. Implementation

The mobile map is implemented in:

- `mobile/lib/shared/widgets/smart_aid_map_view.dart` — reusable map widget, marker rendering, tile layer, retry state, and visible attribution.
- `mobile/lib/features/map/live_map_page.dart` — live multi-layer map page and filters.
- `mobile/lib/features/map/map_controller.dart` — map view state.
- `mobile/lib/features/map/map_repository.dart` — backend map-feed access.
- `mobile/pubspec.yaml` — `flutter_map` and `latlong2` dependencies.

The current tile configuration is:

```dart
const smartAidOsmTileUrl =
    'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const smartAidOsmUserAgentPackageName = 'com.smartaid.mobile';
```

The map widget uses the OpenStreetMap tile layer, a configured package identifier, a built-in cache provider with a 256 MB cache limit, and a visible attribution label:

```text
© OpenStreetMap contributors
```

Map markers and route overlays are rendered by the Flutter client. Operational incident and resource data continue to come from the Smart Aid backend; the mobile client does not connect directly to PostgreSQL.

## 2. API keys and cost

The current OpenStreetMap raster tile implementation does **not** require a Google Maps API key.

The following are not required to display the current mobile map:

- `GOOGLE_MAPS_API_KEY`
- Google Maps SDK for Android or iOS
- Google Routes, Directions, Places, or live traffic APIs

This does not mean every map provider is unlimited or guaranteed to remain free. The standard OpenStreetMap tile service is a community-funded service with usage rules and best-effort availability.

## 3. Standard tile-service requirements

When using `https://tile.openstreetmap.org/`, follow the official [OpenStreetMap Tile Usage Policy](https://operations.osmfoundation.org/policies/tiles/).

Important requirements include:

1. Keep the visible `© OpenStreetMap contributors` attribution readable and on-screen.
2. Send a stable, identifiable application User-Agent; do not impersonate another application or rely on a generic library default.
3. Honour tile caching headers such as `Cache-Control`, `Expires`, and `ETag`. If a cache cannot read the server headers, the policy specifies a minimum seven-day cache period.
4. Request only the tiles needed for interactive map views.
5. Do not bulk-download, scrape, prefetch large areas, create tile archives, or offer offline downloads using the standard tile server.
6. Use HTTPS and do not bypass caches with `no-cache` request headers.

The policy may change. Recheck it before publishing or materially changing map usage.

## 4. Offline and availability boundary

The current standard tile endpoint is not an offline map package. Map tiles require network access unless a previously viewed tile is available in the local cache.

The standard tile service provides best-effort availability and has no service-level availability guarantee. The application displays a tile-load failure message with a retry action when the map cannot load tiles.

Smart Aid's offline safety content and queued emergency requests are separate from offline map tiles. A queued SOS cannot notify responders until the device reconnects and synchronization succeeds.

For offline maps or high-volume production usage, choose a provider whose terms explicitly permit that usage, or operate an appropriately provisioned tile service. Do not implement offline-area downloads using the standard OSM tile endpoint.

## 5. Verification checklist before release

- [ ] Confirm the app's User-Agent is stable and identifies Smart Aid as required by the tile policy.
- [ ] Verify the cache honours provider response headers and does not force no-cache requests.
- [ ] Confirm attribution remains visible on small screens, in Arabic RTL layout, and when map controls are expanded.
- [ ] Verify the retry state when the device is offline or tile requests fail.
- [ ] Test map rendering on a physical Android device.
- [ ] Review tile-provider terms and expected usage before any public or large-scale deployment.

The existence of a local cache and an attribution label in source code is not, by itself, proof that every production tile-policy requirement has been independently verified.
