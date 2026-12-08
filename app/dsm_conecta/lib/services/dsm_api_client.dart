import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

class AdminApiException implements Exception {
  const AdminApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class DashboardRecentEvent {
  const DashboardRecentEvent({
    required this.category,
    required this.occurredAt,
    required this.screen,
    required this.sensorData,
  });

  final String category;
  final DateTime occurredAt;
  final String? screen;
  final Map<String, dynamic>? sensorData;

  factory DashboardRecentEvent.fromJson(Map<String, dynamic> json) {
    final category = json['category'];
    final occurredAt = json['occurred_at'];
    final screen = json['screen'];
    final sensorData = json['sensor_data'];
    if (category is! String ||
        occurredAt is! String ||
        (screen != null && screen is! String) ||
        (sensorData != null && sensorData is! Map<String, dynamic>)) {
      throw const AdminApiException('A API retornou um evento inválido.');
    }
    return DashboardRecentEvent(
      category: category,
      occurredAt: DateTime.parse(occurredAt),
      screen: screen as String?,
      sensorData: sensorData as Map<String, dynamic>?,
    );
  }
}

class DashboardTopScreen {
  const DashboardTopScreen({required this.screen, required this.accessCount});

  final String screen;
  final int accessCount;

  factory DashboardTopScreen.fromJson(Map<String, dynamic> json) {
    final screen = json['screen'];
    final accessCount = json['access_count'];
    if (screen is! String || accessCount is! int) {
      throw const AdminApiException('A API retornou um ranking inválido.');
    }
    return DashboardTopScreen(screen: screen, accessCount: accessCount);
  }
}

class DashboardData {
  const DashboardData({
    required this.generatedAt,
    required this.windowDays,
    required this.activeUsers,
    required this.totalEvents,
    required this.uniqueSessions,
    required this.presenceEvents,
    required this.sensorReadings,
    required this.recentEvents,
    required this.topScreens,
  });

  final DateTime generatedAt;
  final int windowDays;
  final int activeUsers;
  final int totalEvents;
  final int uniqueSessions;
  final int presenceEvents;
  final int sensorReadings;
  final List<DashboardRecentEvent> recentEvents;
  final List<DashboardTopScreen> topScreens;

  factory DashboardData.fromJson(Map<String, dynamic> json) {
    final generatedAt = json['generated_at'];
    final recentEvents = json['recent_events'];
    final topScreens = json['top_screens'];
    if (generatedAt is! String ||
        recentEvents is! List ||
        topScreens is! List) {
      throw const AdminApiException(
        'A API retornou dados inválidos para o painel.',
      );
    }

    return DashboardData(
      generatedAt: DateTime.parse(generatedAt),
      windowDays: _requiredInt(json, 'window_days'),
      activeUsers: _requiredInt(json, 'active_users'),
      totalEvents: _requiredInt(json, 'total_events'),
      uniqueSessions: _requiredInt(json, 'unique_sessions'),
      presenceEvents: _requiredInt(json, 'presence_events'),
      sensorReadings: _requiredInt(json, 'sensor_readings'),
      recentEvents: recentEvents
          .map(
            (event) =>
                DashboardRecentEvent.fromJson(_requireObject(event, 'evento')),
          )
          .toList(growable: false),
      topScreens: topScreens
          .map(
            (screen) =>
                DashboardTopScreen.fromJson(_requireObject(screen, 'tela')),
          )
          .toList(growable: false),
    );
  }
}

class AppSession {
  const AppSession({
    required this.sessionId,
    required this.sessionToken,
    required this.expiresAt,
  });

  final String sessionId;
  final String sessionToken;
  final DateTime expiresAt;
}

class DsmApiClient {
  DsmApiClient({http.Client? client, Uri? baseUri})
    : _client = client ?? http.Client(),
      _baseUri =
          baseUri ??
          Uri.parse(
            const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'https://dsmconecta-delta.vercel.app',
            ),
          );

  final http.Client _client;
  final Uri _baseUri;

  Future<AppSession> startAppSession({required String platform}) async {
    final response = await _client.post(
      _uri('/api/v1/telemetry/session'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'platform': platform}),
    );
    final body = _decodeJson(response);
    if (response.statusCode != 201) {
      throw AdminApiException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
      );
    }

    final sessionId = body['session_id'];
    final sessionToken = body['session_token'];
    final expiresAt = body['expires_at'];
    if (sessionId is! String ||
        sessionToken is! String ||
        expiresAt is! String) {
      throw const AdminApiException(
        'A API retornou dados inválidos para a sessão.',
      );
    }
    return AppSession(
      sessionId: sessionId,
      sessionToken: sessionToken,
      expiresAt: DateTime.parse(expiresAt),
    );
  }

  Future<void> recordSensorConsent({
    required String sessionToken,
    required bool granted,
  }) async {
    final response = await _client.post(
      _uri('/api/v1/telemetry/session/consent'),
      headers: {
        'Authorization': 'Bearer $sessionToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'granted': granted}),
    );
    if (response.statusCode != 200) {
      throw AdminApiException(
        _errorMessage(_decodeJson(response), response.statusCode),
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> sendSensorReading({
    required String sessionId,
    required String sessionToken,
    required DateTime occurredAt,
    required double latitude,
    required double longitude,
    required double accuracyMeters,
    required int eventIdMicros,
    int? lux,
    double? accelerometerX,
    double? accelerometerY,
    double? accelerometerZ,
  }) async {
    final body = <String, Object>{
      'event_id': 'sensor-$sessionId-$eventIdMicros',
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'latitude': latitude,
      'longitude': longitude,
      'accuracy_meters': accuracyMeters,
      'lux': ?lux,
      'accelerometer_x': ?accelerometerX,
      'accelerometer_y': ?accelerometerY,
      'accelerometer_z': ?accelerometerZ,
    };
    final response = await _client.post(
      _uri('/api/v1/telemetry/events/sensor'),
      headers: {
        'Authorization': 'Bearer $sessionToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode(body),
    );
    if (response.statusCode != 200) {
      throw AdminApiException(
        _errorMessage(_decodeJson(response), response.statusCode),
        statusCode: response.statusCode,
      );
    }
  }

  Future<void> endAppSession({required String sessionToken}) async {
    final response = await _client.post(
      _uri('/api/v1/telemetry/session/end'),
      headers: {'Authorization': 'Bearer $sessionToken'},
    );
    if (response.statusCode != 200) {
      throw AdminApiException(
        _errorMessage(_decodeJson(response), response.statusCode),
        statusCode: response.statusCode,
      );
    }
  }

  Future<String> login({
    required String username,
    required String password,
  }) async {
    final response = await _client.post(
      _uri('/api/v1/auth/token'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'username': username, 'password': password}),
    );
    final body = _decodeJson(response);
    if (response.statusCode != 200) {
      throw AdminApiException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
      );
    }

    final token = body['access_token'];
    if (token is! String || token.isEmpty) {
      throw const AdminApiException('A API retornou um token inválido.');
    }
    return token;
  }

  Future<Uint8List> fetchChart({
    required String accessToken,
    required String chart,
    int windowDays = 30,
  }) async {
    final response = await _client.get(
      _uri('/api/v1/metrics/charts/$chart')
          .replace(queryParameters: {'window_days': '$windowDays'}),
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    if (response.statusCode != 200) {
      final body = _decodeJson(response);
      throw AdminApiException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
      );
    }

    if (!response.headers['content-type'].toString().startsWith('image/png')) {
      throw const AdminApiException(
        'A API retornou um formato de imagem inesperado.',
      );
    }
    return response.bodyBytes;
  }

  Future<DashboardData> fetchDashboard({
    required String accessToken,
    int windowDays = 30,
  }) async {
    final response = await _client.get(
      _uri('/api/v1/metrics/dashboard')
          .replace(queryParameters: {'window_days': '$windowDays'}),
      headers: {'Authorization': 'Bearer $accessToken'},
    );
    final body = _decodeJson(response);
    if (response.statusCode != 200) {
      throw AdminApiException(
        _errorMessage(body, response.statusCode),
        statusCode: response.statusCode,
      );
    }
    if (!response.headers['content-type'].toString().startsWith(
      'application/json',
    )) {
      throw const AdminApiException(
        'A API retornou um formato inesperado para o painel.',
      );
    }
    return DashboardData.fromJson(body);
  }

  void close() => _client.close();

  Uri _uri(String path) => _baseUri.resolve(path);

  Map<String, dynamic> _decodeJson(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // The response body may not be JSON when the server is unavailable.
    }
    return const {};
  }

  String _errorMessage(Map<String, dynamic> body, int statusCode) {
    final detail = body['detail'];
    if (detail is String && detail.isNotEmpty) return detail;
    return 'Falha na comunicação com a API (HTTP $statusCode).';
  }
}

int _requiredInt(Map<String, dynamic> json, String field) {
  final value = json[field];
  if (value is! int) {
    throw AdminApiException('A API retornou um valor inválido para $field.');
  }
  return value;
}

Map<String, dynamic> _requireObject(Object? value, String field) {
  if (value is Map<String, dynamic>) return value;
  throw AdminApiException('A API retornou um $field inválido.');
}
