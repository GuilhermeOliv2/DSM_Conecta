import 'dart:convert';

import 'package:dsm_conecta/services/conteudo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response _json(Object corpo, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(corpo)),
  status,
  headers: {'content-type': 'application/json'},
);

ConteudoService _servico(MockClientHandler resposta) =>
    ConteudoService(client: MockClient(resposta), baseUrl: 'http://api.teste');

void main() {
  test('busca o conteúdo publicado no endpoint da API', () async {
    Uri? chamada;
    final servico = _servico((pedido) async {
      chamada = pedido.url;
      return _json([]);
    });

    await servico.listar();

    expect(chamada.toString(), 'http://api.teste/api/v1/content');
  });

  test('transforma a resposta em destaques, mantendo os acentos', () async {
    final servico = _servico(
      (_) async => _json([
        {
          'id': 'a1',
          'title': 'Inscrições abertas',
          'description': 'Vestibular da Fatec',
          'category': 'evento',
          'image_url': null,
          'is_published': true,
        },
      ]),
    );

    final destaques = await servico.listar();

    expect(destaques.single.titulo, 'Inscrições abertas');
    expect(destaques.single.descricao, 'Vestibular da Fatec');
    expect(destaques.single.categoria, 'evento');
    expect(destaques.single.imagemUrl, isNull);
  });

  test('erro da API vira ConteudoException', () {
    final servico = _servico((_) async => _json({'detail': 'x'}, 503));

    expect(servico.listar(), throwsA(isA<ConteudoException>()));
  });

  test('falha de rede vira ConteudoException', () {
    final servico = _servico((_) async => throw http.ClientException('fora'));

    expect(servico.listar(), throwsA(isA<ConteudoException>()));
  });

  test('resposta em formato inesperado vira ConteudoException', () {
    final servico = _servico((_) async => _json({'nada': true}));

    expect(servico.listar(), throwsA(isA<ConteudoException>()));
  });
}
