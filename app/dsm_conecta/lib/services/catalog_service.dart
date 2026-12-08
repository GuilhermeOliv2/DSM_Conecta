import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/course_curriculum.dart';
import '../models/event_item.dart';

class CatalogApiException implements Exception {
  const CatalogApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class CatalogService {
  CatalogService({
    http.Client? client,
    this.baseUrl = const String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: 'https://dsmconecta-delta.vercel.app',
    ),
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;

  Future<List<SemesterCurriculum>> getCurriculum() async {
    final response = await _get('/api/v1/course/curriculum');
    final semesters = jsonDecode(response.body) as List<dynamic>;
    return semesters
        .map(
          (semester) => SemesterCurriculum.fromJson(
            Map<String, dynamic>.from(semester as Map),
          ),
        )
        .toList();
  }

  Future<List<EventItem>> getEvents() async {
    final response = await _get('/api/v1/events');
    final events = jsonDecode(response.body) as List<dynamic>;
    return events
        .map(
          (event) =>
              EventItem.fromJson(Map<String, dynamic>.from(event as Map)),
        )
        .toList();
  }

  Future<http.Response> _get(String path) async {
    final response = await _client.get(
      Uri.parse('$baseUrl$path'),
      headers: const {'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw CatalogApiException(
        'Não foi possível carregar os dados (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    return response;
  }

  void dispose() => _client.close();
}
