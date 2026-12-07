import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/course_subject_details.dart';

class CourseSubjectDetailsException implements Exception {
  const CourseSubjectDetailsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CourseSubjectDetailsService {
  CourseSubjectDetailsService({AssetBundle? bundle})
    : _bundle = bundle ?? rootBundle;

  static const _assetPath = 'assets/data/disciplinas.json';

  final AssetBundle _bundle;

  Future<CourseSubjectDetails> getDetails(String name) async {
    try {
      final content = await _bundle.loadString(_assetPath);
      final records = jsonDecode(content) as List<dynamic>;
      for (final record in records) {
        final details = CourseSubjectDetails.fromJson(
          Map<String, dynamic>.from(record as Map),
        );
        if (details.name == name) return details;
      }
    } on CourseSubjectDetailsException {
      rethrow;
    } catch (error) {
      throw CourseSubjectDetailsException(
        'Não foi possível carregar as informações da disciplina: $error',
      );
    }

    throw CourseSubjectDetailsException(
      'Ainda não há informações cadastradas para "$name".',
    );
  }
}
