import 'package:dsm_conecta/services/catalog_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('CatalogService solicita e converte a matriz curricular', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/course/curriculum');
      expect(request.headers['accept'], 'application/json');
      return http.Response('''
        [
          {
            "semester": 1,
            "subjects": [
              {
                "name": "Desenvolvimento Web I",
                "workloadHours": 80,
                "description": "Fundamentos de desenvolvimento web."
              }
            ]
          }
        ]
        ''', 200);
    });
    final service = CatalogService(client: client, baseUrl: 'http://api.teste');

    final curriculum = await service.getCurriculum();

    expect(curriculum, hasLength(1));
    expect(curriculum.single.semester, 1);
    expect(curriculum.single.subjects.single.name, 'Desenvolvimento Web I');
    expect(curriculum.single.subjects.single.workloadHours, 80);
    service.dispose();
  });

  test('CatalogService aceita agenda sem eventos cadastrados', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/events');
      return http.Response('[]', 200);
    });
    final service = CatalogService(client: client, baseUrl: 'http://api.teste');

    expect(await service.getEvents(), isEmpty);
    service.dispose();
  });

  test('CatalogService informa respostas HTTP malsucedidas', () async {
    final service = CatalogService(
      client: MockClient((_) async => http.Response('erro', 503)),
      baseUrl: 'http://api.teste',
    );

    await expectLater(
      service.getEvents(),
      throwsA(
        isA<CatalogApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          503,
        ),
      ),
    );
    service.dispose();
  });
}
