import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:smartaid_mobile/core/localization/app_localizations.dart';
import 'package:smartaid_mobile/core/theme/app_theme.dart';
import 'package:smartaid_mobile/shared/widgets/smart_aid_map_view.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.build(),
    locale: const Locale('en'),
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: const [
      AppLocalizationsDelegate(),
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: child),
  );
}

void main() {
  testWidgets(
    'SmartAidMapView renders fallback map and incident markers cleanly',
    (tester) async {
      const markers = [
        SmartAidMapMarker(
          id: 'inc-1',
          latitude: 30.0444,
          longitude: 31.2357,
          title: 'Trauma Emergency',
          priority: EmergencyMarkerPriority.critical,
        ),
        SmartAidMapMarker(
          id: 'resp-1',
          latitude: 30.0480,
          longitude: 31.2390,
          title: 'Ambulance 102',
          isResponder: true,
          priority: EmergencyMarkerPriority.standard,
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          const SmartAidMapView(
            centerLatitude: 30.0444,
            centerLongitude: 31.2357,
            markers: markers,
            showFilters: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();

      // Verify filter button exists
      expect(find.byIcon(Icons.filter_list_rounded), findsOneWidget);
      expect(find.text('Filters'), findsOneWidget);

      // Verify map icons rendered
      expect(find.byIcon(Icons.location_on), findsOneWidget);
      expect(find.byIcon(Icons.directions_car_rounded), findsOneWidget);
    },
  );

  testWidgets(
    'SmartAidMapView filter sheet opens and toggles filter switches',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SmartAidMapView(
            centerLatitude: 30.0444,
            centerLongitude: 31.2357,
            showFilters: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open filter sheet
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();

      expect(find.text('Map Layers & Filters'), findsOneWidget);
      expect(find.text('Critical Incidents Only'), findsOneWidget);
      expect(find.text('Show Responders'), findsOneWidget);
      expect(find.text('Show Hospitals'), findsOneWidget);

      // Toggle Critical Incidents Only switch
      await tester.tap(find.text('Critical Incidents Only'));
      await tester.pumpAndSettle();

      // Tap Apply Filters
      await tester.tap(find.text('Apply Filters'));
      await tester.pumpAndSettle();

      // Filter indicator updates
      expect(find.text('1 Active'), findsOneWidget);
    },
  );

  testWidgets(
    'SmartAidMapView renders all 5 marker kinds, opens bottom info sheet, and injects the OpenStreetMap builder',
    (tester) async {
      LatLng? capturedCenter;
      double? capturedZoom;
      List<SmartAidMapMarker>? capturedMarkers;

      const markers = [
        SmartAidMapMarker(
          id: 'inc-1',
          latitude: 30.0444,
          longitude: 31.2357,
          title: 'Cardiac Arrest',
          subtitle: 'CRITICAL',
          kind: SmartAidMarkerKind.incident,
          priority: EmergencyMarkerPriority.critical,
        ),
        SmartAidMapMarker(
          id: 'resp-1',
          latitude: 30.0520,
          longitude: 31.2450,
          title: 'Responder Ali',
          kind: SmartAidMarkerKind.responder,
        ),
        SmartAidMapMarker(
          id: 'hosp-1',
          latitude: 30.0360,
          longitude: 31.2250,
          title: 'Cairo Trauma Hospital',
          kind: SmartAidMarkerKind.hospital,
        ),
        SmartAidMapMarker(
          id: 'aed-1',
          latitude: 30.0520,
          longitude: 31.2250,
          title: 'Metro AED',
          kind: SmartAidMarkerKind.aed,
        ),
        SmartAidMapMarker(
          id: 'amb-1',
          latitude: 30.0360,
          longitude: 31.2450,
          title: 'EMS-102',
          kind: SmartAidMarkerKind.ambulance,
        ),
      ];

      // 1. Headless placeholder verifies all 5 marker icons & tap bottom sheet
      await tester.pumpWidget(
        _wrap(
          const SmartAidMapView(
            centerLatitude: 30.0444,
            centerLongitude: 31.2357,
            markers: markers,
            showFilters: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.location_on), findsOneWidget);
      expect(find.byIcon(Icons.directions_car_rounded), findsOneWidget);
      expect(find.byIcon(Icons.local_hospital_rounded), findsOneWidget);
      expect(find.byIcon(Icons.bolt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.airport_shuttle_rounded), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('map_marker_inc-1')));
      await tester.pumpAndSettle();
      expect(find.text('Cardiac Arrest'), findsOneWidget);
      expect(find.text('Dismiss'), findsOneWidget);
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();

      // 2. Injectable OpenStreetMap builder receives the current camera and markers.
      await tester.pumpWidget(
        _wrap(
          SmartAidMapView(
            centerLatitude: 30.0500,
            centerLongitude: 31.2400,
            zoom: 14.5,
            markers: markers,
            mapBuilder:
                (
                  context, {
                  required initialCenter,
                  required initialZoom,
                  required markers,
                  required polylines,
                  required showUserLocation,
                }) {
                  capturedCenter = initialCenter;
                  capturedZoom = initialZoom;
                  capturedMarkers = markers;
                  return const SizedBox.expand(child: Placeholder());
                },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(capturedCenter?.latitude, closeTo(30.0500, 1e-4));
      expect(capturedCenter?.longitude, closeTo(31.2400, 1e-4));
      expect(capturedZoom, 14.5);
      expect(capturedMarkers?.length, 5);
      expect(
        capturedMarkers!.map((m) => m.id),
        containsAll(['inc-1', 'resp-1', 'hosp-1', 'aed-1', 'amb-1']),
      );
    },
  );

  testWidgets(
    'SmartAidMapView renders the interactive OpenStreetMap test fallback without an API key',
    (tester) async {
      await tester.pumpWidget(
        _wrap(
          const SmartAidMapView(
            centerLatitude: 30.0444,
            centerLongitude: 31.2357,
            showFilters: true,
            markers: [
              SmartAidMapMarker(
                id: 'inc-ph',
                latitude: 30.0444,
                longitude: 31.2357,
                title: 'Medical Assist',
                priority: EmergencyMarkerPriority.standard,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.location_on), findsOneWidget);
      expect(find.byIcon(Icons.filter_list_rounded), findsOneWidget);
      expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
      expect(
        smartAidOsmTileUrl,
        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      );
      expect(smartAidOsmUserAgentPackageName, 'com.smartaid.mobile');
    },
  );
}
