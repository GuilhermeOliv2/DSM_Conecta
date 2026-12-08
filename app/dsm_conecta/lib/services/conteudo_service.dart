import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/destaque.dart';

const enderecoPadraoDaApi = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://dsmconecta-delta.vercel.app',
);

class ConteudoException implements Exception {
  const ConteudoException(this.mensagem);

  final String mensagem;

  @override
  String toString() => mensagem;
}

class ConteudoService {
  ConteudoService({http.Client? client, this.baseUrl = enderecoPadraoDaApi})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;

  Future<List<Destaque>> listar() async {
    try {
      final resposta = await _client
          .get(Uri.parse('$baseUrl/api/v1/content'))
          .timeout(const Duration(seconds: 8));
      if (resposta.statusCode != 200) {
        throw ConteudoException('A API respondeu ${resposta.statusCode}.');
      }
      final corpo = jsonDecode(utf8.decode(resposta.bodyBytes)) as List;
      return [
        for (final item in corpo)
          Destaque.fromJson(item as Map<String, dynamic>),
      ];
    } on ConteudoException {
      rethrow;
    } catch (erro) {
      throw ConteudoException('Não foi possível carregar o conteúdo: $erro');
    }
  }

  void dispose() => _client.close();
}
