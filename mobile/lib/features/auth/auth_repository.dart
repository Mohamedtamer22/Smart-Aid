import 'dart:convert';
import 'package:dio/dio.dart';
import '../../core/network/api_client.dart';
import '../../core/storage/token_store.dart';

enum RegistrationType {
  citizen('CITIZEN'),
  volunteer('VOLUNTEER'),
  hospital('HOSPITAL');

  const RegistrationType(this.apiValue);
  final String apiValue;
}

class Session {
  const Session({
    this.userId,
    required this.accessToken,
    required this.refreshToken,
    required this.displayName,
    required this.email,
    required this.roles,
  });
  final String? userId;
  final String accessToken;
  final String refreshToken;
  final String displayName;
  final String email;
  final List<String> roles;

  String? get resolvedUserId => userId ?? extractUserIdFromJwt(accessToken);

  static String? extractUserIdFromJwt(String? token) {
    if (token == null || token.isEmpty) return null;
    final parts = token.split('.');
    if (parts.length < 2) return null;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(normalized));
      final map = jsonDecode(decoded);
      if (map is Map<String, dynamic>) {
        final sub = map['sub']?.toString();
        if (sub != null && sub.isNotEmpty) return sub;
      }
    } catch (_) {}
    return null;
  }

  factory Session.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    final accessToken = json['accessToken'] as String;
    return Session(
      userId:
          user['id']?.toString() ?? extractUserIdFromJwt(accessToken),
      accessToken: accessToken,
      refreshToken: json['refreshToken'] as String,
      displayName: user['displayName'] as String,
      email: user['email'] as String,
      roles: (user['roles'] as List<dynamic>).cast<String>(),
    );
  }
  factory Session.fromCachedJson(
    String value, {
    required String accessToken,
    required String refreshToken,
  }) {
    final json = jsonDecode(value) as Map<String, dynamic>;
    return Session(
      userId:
          json['userId']?.toString() ?? extractUserIdFromJwt(accessToken),
      accessToken: accessToken,
      refreshToken: refreshToken,
      displayName: json['displayName'] as String,
      email: json['email'] as String,
      roles: (json['roles'] as List<dynamic>).cast<String>(),
    );
  }
  String toCachedJson() => jsonEncode({
    if (userId != null) 'userId': userId,
    'displayName': displayName,
    'email': email,
    'roles': roles,
  });
}

class AuthRepository {
  AuthRepository(this._api, this._tokens);
  final ApiClient _api;
  final TokenStore _tokens;
  Future<Session?> restore() async {
    final access = await _tokens.readAccess();
    final refresh = await _tokens.readRefresh();
    final cached = await _tokens.readSession();
    if (access == null || refresh == null || cached == null) return null;

    if (access.startsWith('offline-demo-') ||
        refresh.startsWith('offline-demo-')) {
      await _tokens.clear();
      return null;
    }

    try {
      return Session.fromCachedJson(
        cached,
        accessToken: access,
        refreshToken: refresh,
      );
    } on FormatException {
      await _tokens.clear();
      return null;
    }
  }

  Future<Session> login({required String email, required String password}) =>
      _authenticate('/api/auth/login', {'email': email, 'password': password});
  Future<Session> register({
    required String email,
    required String password,
    required String displayName,
    required RegistrationType accountType,
    String? organizationName,
    String? registrationNumber,
  }) => _authenticate('/api/auth/register', {
    'email': email,
    'password': password,
    'displayName': displayName,
    'accountType': accountType.apiValue,
    if (organizationName != null && organizationName.trim().isNotEmpty)
      'organizationName': organizationName.trim(),
    if (registrationNumber != null && registrationNumber.trim().isNotEmpty)
      'registrationNumber': registrationNumber.trim(),
  });
  Future<Session> _authenticate(String path, Map<String, String> body) async {
    try {
      final response = await _api.post<Map<String, dynamic>>(path, data: body);
      final session = Session.fromJson(response.data!);
      await _tokens.write(
        access: session.accessToken,
        refresh: session.refreshToken,
      );
      await _tokens.writeSession(session.toCachedJson());
      return session;
    } on DioException catch (error) {
      throw ApiFailure.fromDio(error);
    }
  }

  Future<void> logout() async {
    final refresh = await _tokens.readRefresh();
    try {
      if (refresh != null) {
        await _api.post<void>(
          '/api/auth/logout',
          data: {'refreshToken': refresh},
        );
      }
    } on DioException {
      /* Local logout remains safe. */
    }
    await _tokens.clear();
  }
}
