import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartaid_mobile/core/localization/app_localizations.dart';
import 'package:smartaid_mobile/core/location/location_service.dart';
import 'package:smartaid_mobile/core/network/api_client.dart';
import 'package:smartaid_mobile/core/storage/token_store.dart';
import 'package:smartaid_mobile/core/theme/app_theme.dart';
import 'package:smartaid_mobile/features/auth/auth_controller.dart';
import 'package:smartaid_mobile/features/auth/auth_repository.dart';
import 'package:smartaid_mobile/features/emergency/active_emergency_page.dart';
import 'package:smartaid_mobile/features/emergency/emergency_repository.dart';
import 'package:smartaid_mobile/features/incidents/incidents_controller.dart';
import 'package:smartaid_mobile/features/map/live_map_page.dart';
import 'package:smartaid_mobile/features/map/map_controller.dart';
import 'package:smartaid_mobile/features/map/map_models.dart';
import 'package:smartaid_mobile/features/map/map_repository.dart';
import 'package:smartaid_mobile/features/resources/nearby_resources_page.dart';
import 'package:smartaid_mobile/features/resources/resource_controller.dart';
import 'package:smartaid_mobile/features/resources/resource_repository.dart';

class _FakeMapRepository extends MapRepository {
  _FakeMapRepository()
    : super(ApiClient(TokenStore(const FlutterSecureStorage())));

  MapFilterState? lastFilter;
  int callCount = 0;

  @override
  Future<MapFeed> fetchFeed(
    MapFilterState filter, {
    double? lat,
    double? lon,
  }) async {
    lastFilter = filter;
    callCount++;
    return MapFeed(
      prototypeDisclaimer:
          'Prototype map view — not live traffic routing or certified dispatch.',
      roleScope: 'EMS_ADMIN',
      incidents: [
        if (filter.includeIncidents &&
            (filter.priorities.isEmpty ||
                filter.priorities.contains('CRITICAL')))
          const MapIncidentMarker(
            id: 'inc-101',
            emergencyType: 'CARDIAC',
            priority: 'CRITICAL',
            status: 'SEARCHING',
            latitude: 30.0444,
            longitude: 31.2357,
            assignedResponderCount: 1,
            triagePriority: 'RED',
            notesSummary: 'Chest pain near metro',
          ),
      ],
      responders: [
        if (filter.includeResponders)
          const MapResponderMarker(
            volunteerId: 'resp-101',
            displayName: 'Responder Tariq',
            latitude: 30.0550,
            longitude: 31.2480,
            available: true,
            taskType: 'PRIMARY_RESPONSE',
            distanceKm: 0.7,
            skills: ['CPR', 'AED'],
          ),
      ],
      hospitals: [
        if (filter.includeHospitals)
          const HospitalResource(
            id: 'hosp-101',
            name: 'Cairo Trauma Center',
            latitude: 30.0340,
            longitude: 31.2240,
            updatedAt: null,
            estimatedCongestion: 42,
            verified: true,
            specialties: ['CARDIOLOGY', 'TRAUMA'],
            resources: ['ICU_BED', 'CT_SCAN'],
            sandboxData: true,
          ),
      ],
      aeds: [
        if (filter.includeAeds)
          const AedResource(
            id: 'aed-101',
            label: 'Tahrir Station AED',
            resourceType: 'AED',
            latitude: 30.0550,
            longitude: 31.2240,
            availabilityStatus: 'AVAILABLE',
            verified: true,
            distanceMeters: 180,
          ),
      ],
      ambulances: [
        if (filter.includeAmbulances)
          const AmbulanceResource(
            id: 'amb-101',
            callSign: 'AMB-CAIRO-12',
            status: 'AVAILABLE',
            latitude: 30.0340,
            longitude: 31.2480,
          ),
      ],
    );
  }
}

class _FakeSessionController extends SessionController {
  _FakeSessionController(this._session);
  final Session _session;

  @override
  Future<Session?> build() async => _session;
}

class _FakeUserLocationNotifier extends UserLocationNotifier {
  @override
  Future<LocationResult> build() async =>
      const LocationResult(status: LocationStatus.unavailable);
}

class _FakeHospitalsNotifier extends VerifiedHospitalsNotifier {
  @override
  Future<List<HospitalResource>> build() async => const [
    HospitalResource(
      id: 'hosp-01',
      name: 'Cairo Trauma Hospital (مستشفى القاهرة للطوارئ)',
      latitude: 30.0444,
      longitude: 31.2357,
      updatedAt: null,
      estimatedCongestion: 35,
      verified: true,
      specialties: ['TRAUMA'],
      resources: ['ICU'],
      sandboxData: true,
    ),
  ];
}

class _FakeAedsNotifier extends VerifiedAedsNotifier {
  @override
  Future<List<AedResource>> build() async => const [];
}

class _FakeAmbulancesNotifier extends AmbulancesNotifier {
  @override
  Future<List<AmbulanceResource>> build() async => const [];
}

Widget _wrap({
  required Widget child,
  required List<dynamic> overrides,
  Locale locale = const Locale('en'),
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.build(),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: child,
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test(
    'MapFeed.fromJson and MapFilterState.toQueryParameters serialize M1 contract',
    () {
      const filter = MapFilterState(
        priorities: {'CRITICAL', 'HIGH'},
        statuses: {'SEARCHING'},
        emergencyTypes: {'CARDIAC'},
        includeIncidents: true,
        includeResponders: true,
        includeHospitals: true,
        includeAeds: true,
        includeAmbulances: false,
        radiusKm: 25.0,
      );
      final params = filter.toQueryParameters(lat: 30.0444, lon: 31.2357);
      expect(params['priority'], 'CRITICAL,HIGH');
      expect(params['status'], 'SEARCHING');
      expect(params['emergencyType'], 'CARDIAC');
      expect(params['includeAeds'], 'true');
      expect(params['includeAmbulances'], 'false');
      expect(params['radiusKm'], '25.0');

      final feed = MapFeed.fromJson({
        'prototypeDisclaimer': 'Prototype map',
        'roleScope': 'EMS_ADMIN',
        'incidents': [
          {
            'id': 'i1',
            'emergencyType': 'CARDIAC',
            'priority': 'CRITICAL',
            'status': 'SEARCHING',
            'latitude': 30.04,
            'longitude': 31.23,
            'assignedResponderCount': 2,
          },
        ],
        'responders': [
          {
            'volunteerId': 'v1',
            'displayName': 'Omar',
            'latitude': 30.05,
            'longitude': 31.24,
            'available': true,
            'skills': ['CPR'],
          },
        ],
        'hospitals': [
          {
            'id': 'h1',
            'name': 'Central ER',
            'latitude': 30.06,
            'longitude': 31.25,
            'estimatedCongestion': 58,
            'verified': true,
            'specialties': ['CARDIOLOGY'],
            'resources': ['CATH_LAB'],
            'sandboxData': true,
          },
        ],
      });
      expect(feed.incidents.single.assignedResponderCount, 2);
      expect(feed.responders.single.displayName, 'Omar');
      expect(feed.hospitals.single.estimatedCongestion, 58);
      expect(feed.hospitals.single.sandboxData, isTrue);
    },
  );

  testWidgets(
    'LiveMapPage renders EMS markers, opens info sheets, and applies filters',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeMapRepository();
      const emsSession = Session(
        accessToken: 't',
        refreshToken: 'r',
        displayName: 'EMS Lead',
        email: 'ems@smartaid.local',
        roles: ['EMS'],
      );

      await tester.pumpWidget(
        _wrap(
          child: const LiveMapPage(),
          overrides: [
            mapRepositoryProvider.overrideWithValue(fakeRepo),
            sessionControllerProvider.overrideWith(
              () => _FakeSessionController(emsSession),
            ),
            userLocationProvider.overrideWith(_FakeUserLocationNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // R5 prototype banner + all 5 layers visible for EMS
      expect(find.textContaining('Prototype map view'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('map_marker_inc_inc-101')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('map_marker_resp_resp-101')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('map_marker_hosp_hosp-101')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('map_marker_amb_amb-101')),
        findsOneWidget,
      );

      // Tap incident marker -> incident info sheet with Smart ER action for EMS
      await tester.tap(find.byKey(const ValueKey('map_marker_inc_inc-101')));
      await tester.pumpAndSettle();
      expect(find.text('Chest pain near metro'), findsOneWidget);
      expect(find.text('Open Smart ER'), findsOneWidget);
      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Tap hospital marker -> hospital info sheet with congestion% + sandbox pill
      await tester.tap(find.byKey(const ValueKey('map_marker_hosp_hosp-101')));
      await tester.pumpAndSettle();
      expect(find.text('Cairo Trauma Center'), findsOneWidget);
      expect(find.text('42%'), findsOneWidget);
      expect(find.text('DEMO • LOCAL_SANDBOX'), findsOneWidget);
      await tester.ensureVisible(find.text('Close'));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Open filter sheet, enable AEDs, apply filters
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Map Filters'), findsOneWidget);
      await tester.tap(find.text('AED Devices').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply Filters'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(fakeRepo.lastFilter?.includeAeds, isTrue);
      expect(
        find.byKey(const ValueKey('map_marker_aed_aed-101')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'LiveMapPage hides Ambulance layer toggle for USER role & renders Arabic RTL 320px/1.4x without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final fakeRepo = _FakeMapRepository();
      const userSession = Session(
        accessToken: 't',
        refreshToken: 'r',
        displayName: 'Citizen',
        email: 'citizen@smartaid.local',
        roles: ['USER'],
      );

      await tester.pumpWidget(
        _wrap(
          child: const LiveMapPage(),
          locale: const Locale('ar'),
          textScale: 1.4,
          overrides: [
            mapRepositoryProvider.overrideWithValue(fakeRepo),
            sessionControllerProvider.overrideWith(
              () => _FakeSessionController(userSession),
            ),
            userLocationProvider.overrideWith(_FakeUserLocationNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('سيارات الإسعاف'), findsNothing);
    },
  );

  testWidgets(
    'NearbyResourcesPage View on Map navigates to LiveMapPage (no SnackBar stub)',
    (tester) async {
      final fakeRepo = _FakeMapRepository();
      const userSession = Session(
        accessToken: 't',
        refreshToken: 'r',
        displayName: 'Citizen',
        email: 'citizen@smartaid.local',
        roles: ['USER'],
      );

      await tester.pumpWidget(
        _wrap(
          child: const NearbyResourcesPage(initialTab: 0),
          overrides: [
            verifiedHospitalsProvider.overrideWith(_FakeHospitalsNotifier.new),
            verifiedAedsProvider.overrideWith(_FakeAedsNotifier.new),
            ambulancesProvider.overrideWith(_FakeAmbulancesNotifier.new),
            mapRepositoryProvider.overrideWithValue(fakeRepo),
            sessionControllerProvider.overrideWith(
              () => _FakeSessionController(userSession),
            ),
            userLocationProvider.overrideWith(_FakeUserLocationNotifier.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Congestion 35%'), findsOneWidget);
      expect(find.text('Directions'), findsOneWidget);

      await tester.tap(find.text('Directions'));
      await tester.pumpAndSettle();
      expect(find.text('View on Map'), findsOneWidget);

      await tester.tap(find.text('View on Map'));
      await tester.pumpAndSettle();

      expect(find.byType(LiveMapPage), findsOneWidget);
      expect(
        find.textContaining('Sending destination coordinates'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'ActiveEmergencyPage plots assigned responder coordinates on SmartAidMapView',
    (tester) async {
      final incident = EmergencyIncident(
        id: 'inc-active-1',
        emergencyType: 'CARDIAC',
        status: 'RESPONDER_ASSIGNED',
        priority: 'CRITICAL',
        latitude: 30.0444,
        longitude: 31.2357,
        createdAt: DateTime.utc(2026, 11, 26, 12, 0),
      );
      final detail = EmergencyIncidentDetail(
        incident: incident,
        timeline: const [],
        responders: const [
          EmergencyResponder(
            volunteerId: 'v-1',
            volunteerName: 'Responder Kareem',
            taskType: 'PRIMARY_RESPONSE',
            responseStatus: 'ACCEPTED',
            etaMinutes: 3,
            taskNotes: 'Bringing AED unit',
            latitude: 30.0460,
            longitude: 31.2375,
          ),
        ],
      );

      await tester.pumpWidget(
        _wrap(
          child: ActiveEmergencyPage(incident: incident),
          overrides: [
            incidentDetailProvider(
              'inc-active-1',
            ).overrideWith((ref) => Future.value(detail)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('map_marker_inc-active-1')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('map_marker_resp_v-1')), findsOneWidget);
      expect(find.text('Open Live Map'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Bringing AED unit'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Bringing AED unit'), findsOneWidget);
    },
  );
}
