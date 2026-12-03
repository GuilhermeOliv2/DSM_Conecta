import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/dashboard_metrics.dart';

class MetricsApiException implements Exception {
  const MetricsApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class MetricsService {
  MetricsService({
    http.Client? client,
    this.baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'http://127.0.0.1:8000',
    ),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;

  Future<DashboardMetrics> getSummary({
    required String token,
    required int windowMinutes,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/api/v1/metrics/summary',
    ).replace(queryParameters: {'window_minutes': '$windowMinutes'});

    final response = await _client.get(
      uri,
      headers: {
        'Authorization': 'Bearer $token',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      return DashboardMetrics.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }

    if (response.statusCode == 401) {
      throw const MetricsApiException(
        'Token administrativo inválido.',
        statusCode: 401,
      );
    }
    if (response.statusCode == 503) {
      throw const MetricsApiException(
        'A API não está configurada com um token administrativo.',
        statusCode: 503,
      );
    }

    throw MetricsApiException(
      'Não foi possível carregar as métricas '
      '(HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
    );
  }

  void dispose() {
    _client.close();
  }
}
