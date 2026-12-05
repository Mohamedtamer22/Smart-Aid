import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartaid_mobile/core/config/app_config.dart';
import 'package:smartaid_mobile/core/localization/app_localizations.dart';
import 'package:smartaid_mobile/core/location/location_service.dart';
import 'package:smartaid_mobile/core/network/api_client.dart';
import 'package:smartaid_mobile/core/storage/token_store.dart';
import 'package:smartaid_mobile/core/theme/app_theme.dart';
import 'package:smartaid_mobile/features/admin/admin_controller.dart';
import 'package:smartaid_mobile/features/admin/admin_repository.dart';
import 'package:smartaid_mobile/features/admin/admin_users_page.dart';
import 'package:smartaid_mobile/features/analytics/analytics_repository.dart';
import 'package:smartaid_mobile/features/auth/auth_repository.dart';
import 'package:smartaid_mobile/features/disaster/disaster_repository.dart';
import 'package:smartaid_mobile/features/emergency/emergency_repository.dart';
import 'package:smartaid_mobile/features/emergency/sos_confirmation_sheet.dart';
import 'package:smartaid_mobile/features/emergency/sos_controller.dart';
import 'package:smartaid_mobile/features/ems/ems_repository.dart';
import 'package:smartaid_mobile/features/healthcare/organization_portal_page.dart';
import 'package:smartaid_mobile/features/notifications/notifications_repository.dart';
import 'package:smartaid_mobile/features/offline/offline_emergency_page.dart';
import 'package:smartaid_mobile/features/profile/profile_repository.dart';
import 'package:smartaid_mobile/features/resources/resource_repository.dart';
import 'package:smartaid_mobile/features/training/training_repository.dart';
import 'package:smartaid_mobile/features/volunteer/volunteer_repository.dart';

class _OfflineNetworkApiClient implements ApiClient {
  @override
  Future<Response<T>> get<T>(String path) async => throw DioException(
    requestOptions: RequestOptions(path: path),
    type: DioExceptionType.connectionError,
  );

  @override
  Future<Response<T>> post<T>(String path, {Object? data, Options? options}) =>
      get<T>(path);

  @override
  Future<Response<T>> put<T>(String path, {Object? data}) => get<T>(path);

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) => get<T>(path);

  @override
  Future<Response<T>> delete<T>(String path) => get<T>(path);
}

class _InMemoryTokenStore extends TokenStore {
  _InMemoryTokenStore() : super(const FlutterSecureStorage());
  String? _access;
  String? _refresh;
  String? _session;
  bool cleared = false;

  @override
  Future<void> write({required String access, required String refresh}) async {
    _access = access;
    _refresh = refresh;
  }

  @override
  Future<void> writeSession(String json) async {
    _session = json;
  }

  @override
  Future<String?> readAccess() async => _access;

  @override
  Future<String?> readRefresh() async => _refresh;

  @override
  Future<String?> readSession() async => _session;

  @override
  Future<void> clear() async {
    cleared = true;
    _access = null;
    _refresh = null;
    _session = null;
  }
}

class _LabAndDoctorFakeApiClient implements ApiClient {
  String? submittedLabSummary;

  @override
  Future<Response<T>> get<T>(String path) async {
    final List<dynamic> data = switch (path) {
      '/api/lab-appointments' => [
        {'id': 'lab-1', 'status': 'SCHEDULED', 'resultSummary': null},
      ],
      '/api/provider-appointments' => [
        {
          'id': 'pa-1',
          'appointmentType': 'TELEMEDICINE',
          'chiefComplaint': 'Chest tightness follow-up',
          'status': 'SCHEDULED',
        },
      ],
      '/api/handovers/pending' => [
        {
          'id': 'ho-doc-1',
          'triageSummary': 'Trauma Handover #1',
          'vitalSigns': 'BP 110/70 • HR 92',
        },
      ],
      _ => <dynamic>[],
    };
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: data as T,
    );
  }

  @override
  Future<Response<T>> put<T>(String path, {Object? data}) async {
    if (path.contains('/result') && data is Map) {
      submittedLabSummary = data['resultSummary']?.toString();
    }
    return Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: <String, dynamic>{} as T,
    );
  }

  @override
  Future<Response<T>> post<T>(String path, {Object? data, Options? options}) =>
      Future.value(
        Response<T>(
          requestOptions: RequestOptions(path: path),
          statusCode: 200,
          data: <String, dynamic>{} as T,
        ),
      );

  @override
  Future<Response<T>> patch<T>(String path, {Object? data}) => Future.value(
    Response<T>(
      requestOptions: RequestOptions(path: path),
      statusCode: 200,
      data: <String, dynamic>{} as T,
    ),
  );

  @override
  Future<Response<T>> delete<T>(String path) => get<T>(path);
}

class _ErrorSosController extends SosController {
  @override
  Future<EmergencyIncident?> build() async => null;

  @override
  Future<void> send({
    EmergencyTriage? triage,
    String emergencyType = 'MEDICAL',
    String? notes,
  }) async {
    state = AsyncError(
      const SosFailure(SosFailureKind.network),
      StackTrace.current,
    );
  }
}

class _UnavailableLocationNotifier extends UserLocationNotifier {
  @override
  Future<LocationResult> build() async =>
      const LocationResult(status: LocationStatus.unavailable);
}

Widget _wrap(Widget child, {List<dynamic> overrides = const []}) {
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.build(),
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('F11 Repository & Config Contract Integrity', () {
    test(
      'All repositories propagate ApiFailure on network error (no fake fallbacks)',
      () async {
        final api = _OfflineNetworkApiClient();
        final tokens = _InMemoryTokenStore();

        await expectLater(
          AuthRepository(api, tokens).login(email: 'a@b.c', password: 'pw'),
          throwsA(isA<ApiFailure>()),
        );
        expect(await tokens.readAccess(), isNull);

        await expectLater(
          EmergencyRepository(api).createManual(30, 31, idempotencyKey: 'k1'),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          EmergencyRepository(api).mine(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          EmsRepository(api).dashboard(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          EmsRepository(api).assignResponders('i1', const []),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          VolunteerRepository(api).dashboard(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          AdminRepository(api).getOverview(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          DisasterRepository(api).getOverview(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          AnalyticsRepository(api).getDashboard(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          TrainingRepository(api).submitQuiz('c1', [0]),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          ProfileRepository(api).medicalProfile(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          NotificationsRepository(api).all(),
          throwsA(isA<ApiFailure>()),
        );
        await expectLater(
          ResourceRepository(api).verifiedHospitals(),
          throwsA(isA<ApiFailure>()),
        );
      },
    );

    test(
      'EmergencyRepository propagates ApiFailure without fabricating INC-OFFLINE- IDs',
      () async {
        final api = _OfflineNetworkApiClient();
        await expectLater(
          EmergencyRepository(
            api,
          ).createManual(30.0444, 31.2357, idempotencyKey: 'k-off'),
          throwsA(isA<ApiFailure>()),
        );
      },
    );

    test('AuthRepository.restore clears legacy offline-demo-* tokens', () async {
      final api = _OfflineNetworkApiClient();
      final tokens = _InMemoryTokenStore()
        .._access = 'offline-demo-access-token'
        .._refresh = 'offline-demo-refresh-token'
        .._session =
            '{"displayName":"Old","email":"u@smartaid.local","roles":["USER"]}';

      final restored = await AuthRepository(api, tokens).restore();
      expect(restored, isNull);
      expect(tokens.cleared, isTrue);
    });

    test(
      'AppConfig defaults to 10.0.2.2 and preserves 10.0.2.2 across initialize()',
      () async {
        SharedPreferences.setMockInitialValues({
          'smartaid_api_base_url': 'http://10.0.2.2:8080',
        });
        await AppConfig.initialize();
        expect(AppConfig.apiBaseUrl, 'http://10.0.2.2:8080');
        expect(AppConfig.defaultBaseUrl, 'http://10.0.2.2:8080');
      },
    );
  });

  group('F11 Citizen Offline SOS, Org Portal & Admin 9 Roles UI', () {
    testWidgets(
      'SosConfirmationSheet routes network failures to OfflineEmergencyPage with explicit non-alerted notice',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            const Scaffold(body: SosConfirmationSheet()),
            overrides: [
              sosControllerProvider.overrideWith(_ErrorSosController.new),
              userLocationProvider.overrideWith(
                _UnavailableLocationNotifier.new,
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Send alert'));
        await tester.pumpAndSettle();

        expect(
          find.text('Queue Offline Draft (Not Alerted Until Synced)'),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Queue Offline Draft (Not Alerted Until Synced)'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(
          find.text('Queue Offline Draft (Not Alerted Until Synced)'),
        );
        await tester.pumpAndSettle();

        expect(find.byType(OfflineEmergencyPage), findsOneWidget);
        expect(
          find.textContaining(
            'Responders are NOT alerted until queued drafts are synced online',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'OrganizationPortalPage Lab Staff requires dialog input instead of hardcoded lab string',
      (tester) async {
        final api = _LabAndDoctorFakeApiClient();
        const labSession = Session(
          accessToken: 't',
          refreshToken: 'r',
          displayName: 'Lab Staff',
          email: 'demo.lab@smartaid.local',
          roles: ['LAB_STAFF'],
        );

        await tester.pumpWidget(
          _wrap(
            const OrganizationPortalPage(session: labSession),
            overrides: [apiClientProvider.overrideWithValue(api)],
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Publish'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Publish'));
        await tester.pumpAndSettle();

        expect(find.text('Publish Lab Result'), findsWidgets);
        await tester.tap(find.text('Insert [LOCAL_SANDBOX PROTOTYPE] Sample'));
        await tester.pumpAndSettle();

        await tester.tap(
          find.widgetWithText(FilledButton, 'Publish Lab Result'),
        );
        await tester.pumpAndSettle();

        expect(api.submittedLabSummary, contains('[LOCAL_SANDBOX PROTOTYPE]'));
        expect(
          api.submittedLabSummary,
          isNot('Verified Lab Panel Complete — Normal Range'),
        );
      },
    );

    testWidgets(
      'OrganizationPortalPage Doctor renders pending medical handovers',
      (tester) async {
        final api = _LabAndDoctorFakeApiClient();
        const docSession = Session(
          accessToken: 't',
          refreshToken: 'r',
          displayName: 'Dr. Ali',
          email: 'demo.doctor@smartaid.local',
          roles: ['DOCTOR'],
        );

        await tester.pumpWidget(
          _wrap(
            const OrganizationPortalPage(session: docSession),
            overrides: [apiClientProvider.overrideWithValue(api)],
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Trauma Handover #1'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Trauma Handover #1'), findsOneWidget);
        expect(find.text('Acknowledge Handover'), findsOneWidget);
      },
    );

    testWidgets('AdminUsersPage role editor includes all 9 platform roles', (
      tester,
    ) async {
      final users = [
        UserSummary(
          id: 'u-1',
          email: 'user@smartaid.local',
          displayName: 'Test Member',
          enabled: true,
          roles: const ['USER'],
          createdAt: DateTime.utc(2026, 11, 26),
        ),
      ];

      await tester.pumpWidget(
        _wrap(
          const AdminUsersPage(),
          overrides: [
            adminUsersProvider.overrideWith((ref) => Future.value(users)),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.manage_accounts_outlined));
      await tester.pumpAndSettle();

      for (final role in const [
        'USER',
        'VOLUNTEER',
        'EMS',
        'HOSPITAL',
        'PHARMACIST',
        'BLOOD_BANK_STAFF',
        'LAB_STAFF',
        'DOCTOR',
        'ADMIN',
      ]) {
        expect(find.text(role), findsWidgets);
      }
    });
  });
}
