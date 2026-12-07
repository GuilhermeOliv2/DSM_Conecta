import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dsm_conecta/main.dart';
import 'package:dsm_conecta/services/catalog_service.dart';
import 'package:dsm_conecta/services/conteudo_service.dart';
import 'package:dsm_conecta/services/dsm_api_client.dart';
import 'package:dsm_conecta/services/telemetry_service.dart';

void main() {
  testWidgets('cursos apresenta lista de disciplinas DSM', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(NavigationDestination, 'Cursos'));
    await tester.pumpAndSettle();

    expect(find.text('Disciplinas DSM'), findsOneWidget);
    expect(find.text('1º Semestre'), findsOneWidget);
    expect(find.text('Algoritmos e Lógica de Programação'), findsOneWidget);
    expect(find.text('Desenvolvimento Web I'), findsOneWidget);
    expect(find.byIcon(Icons.account_tree), findsOneWidget);
    expect(find.byIcon(Icons.code), findsOneWidget);
  });

  testWidgets('eventos apresenta filtros e agenda mensal', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(NavigationDestination, 'Eventos'));
    await tester.pumpAndSettle();

    expect(find.text('Eventos'), findsWidgets);
    expect(find.text('Próximos'), findsOneWidget);
    expect(find.text('Passados'), findsOneWidget);
    expect(
      find.text(
        'Ainda não há eventos cadastrados. Volte mais tarde '
        'para conferir a agenda do DSM.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('navegação não é enviada antes do consentimento', (
    WidgetTester tester,
  ) async {
    final transporte = _TestTelemetryTransport();
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(transport: transporte),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.event_outlined));
    await tester.pumpAndSettle();

    expect(transporte.topicos, isEmpty);
  });

  testWidgets('requires explicit consent before enabling sensors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Privacidade e sensores'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Consentimento não concedido. Nenhum sensor será iniciado.'),
      200,
      scrollable: find.byType(Scrollable),
    );
    expect(
      find.text('Consentimento não concedido. Nenhum sensor será iniciado.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Consentimento concedido. A integração dos sensores poderá ser iniciada.',
      ),
      findsNothing,
    );

    await tester.scrollUntilVisible(
      find.text('Autorizo o envio dos sensores descritos acima.'),
      200,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(
      find.text('Autorizo o envio dos sensores descritos acima.'),
    );
    await tester.pump();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Autorizar uso dos sensores'),
    );
    await tester.pump();

    expect(
      find.text(
        'Consentimento concedido. A integração dos sensores poderá ser iniciada.',
      ),
      findsOneWidget,
    );

    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Revogar consentimento'),
      200,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Revogar consentimento'),
    );
    await tester.pump();

    await tester.scrollUntilVisible(
      find.text('Consentimento não concedido. Nenhum sensor será iniciado.'),
      200,
      scrollable: find.byType(Scrollable),
    );
    expect(
      find.text('Consentimento não concedido. Nenhum sensor será iniciado.'),
      findsOneWidget,
    );
  });

  testWidgets('requires admin login and loads dashboard charts from the API', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requests = <http.Request>[];
    final apiClient = DsmApiClient(
      baseUri: Uri.parse('https://api.example.test'),
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v1/auth/token') {
          return http.Response(
            jsonEncode({
              'access_token': 'test-token',
              'token_type': 'bearer',
              'expires_in': 900,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/v1/metrics/dashboard') {
          return http.Response(
            jsonEncode({
              'generated_at': '2026-12-01T10:00:00Z',
              'window_days': 30,
              'active_users': 2,
              'total_events': 12,
              'unique_sessions': 3,
              'presence_events': 4,
              'sensor_readings': 6,
              'recent_events': [
                {
                  'category': 'interacao',
                  'occurred_at': '2026-12-01T09:00:00Z',
                  'screen': 'home',
                  'sensor_data': null,
                },
              ],
              'top_screens': [
                {'screen': 'home', 'access_count': 7},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response.bytes(
          base64Decode(
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/lS8AAAAASUVORK5CYII=',
          ),
          200,
          headers: {'content-type': 'image/png'},
        );
      }),
    );

    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        apiClient: apiClient,
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(NavigationDestination, 'Painel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar no painel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('admin-username')), 'admin');
    await tester.enterText(find.byKey(const Key('admin-password')), 'secret');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Usuários ativos'), findsOneWidget);
    expect(find.text('Suporte'), findsNothing);
    expect(find.text('Plataformas'), findsOneWidget);
    expect(find.text('Leituras dos sensores'), findsNWidgets(2));
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Eventos registrados'), findsOneWidget);
    expect(find.text('Telas mais acessadas'), findsOneWidget);
    expect(find.text('home'), findsWidgets);
    expect(find.byKey(const Key('chart-active-users')), findsOneWidget);
    expect(find.byKey(const Key('chart-platforms')), findsOneWidget);
    expect(find.byKey(const Key('chart-sensor-readings')), findsOneWidget);

    expect(requests, hasLength(5));
    expect(requests.first.url.path, '/api/v1/auth/token');
    expect(jsonDecode(requests.first.body), {
      'username': 'admin',
      'password': 'secret',
    });
    for (final request in requests.skip(1)) {
      expect(request.headers['authorization'], 'Bearer test-token');
    }
    expect(
      requests
          .where(
            (request) => request.url.path.startsWith('/api/v1/metrics/charts/'),
          )
          .map((request) => request.url.path.split('/').last)
          .toSet(),
      {'active-users', 'platforms', 'sensor-readings'},
    );

    await tester.tap(find.byTooltip('Abrir menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Uso dos sensores'));
    await tester.pumpAndSettle();

    expect(find.text('Consentimento para coleta'), findsOneWidget);
  });

  for (final (item, esperado) in const [
    ('Cursos', 'Disciplinas DSM'),
    ('Eventos', 'Próximos'),
  ]) {
    testWidgets('menu do painel abre a aba $item do app', (tester) async {
      final apiClient = DsmApiClient(
        baseUri: Uri.parse('https://api.example.test'),
        client: MockClient((request) async {
          if (request.url.path == '/api/v1/auth/token') {
            return http.Response(
              jsonEncode({'access_token': 't', 'expires_in': 900}),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{"detail":"indisponível"}',
            503,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      await tester.pumpWidget(
        DsmConectaApp(
          onConsentChanged: (_) async {},
          apiClient: apiClient,
          catalogService: _catalogService(),
          conteudoService: _conteudoService(),
          telemetryService: TelemetryService(
            transport: _TestTelemetryTransport(),
          ),
        ),
      );
      await tester.tap(find.widgetWithText(NavigationDestination, 'Painel'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar no painel'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('admin-username')), 'a');
      await tester.enterText(find.byKey(const Key('admin-password')), 'b');
      await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Abrir menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, item));
      await tester.pumpAndSettle();

      expect(find.text(esperado), findsOneWidget);
    });
  }

  testWidgets('o login do painel vale até o app fechar', (tester) async {
    var logins = 0;
    final apiClient = DsmApiClient(
      baseUri: Uri.parse('https://api.example.test'),
      client: MockClient((request) async {
        if (request.url.path == '/api/v1/auth/token') {
          logins++;
          return http.Response(
            jsonEncode({'access_token': 't', 'expires_in': 900}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '{"detail":"indisponível"}',
          503,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(_app(apiClient: apiClient));
    await tester.tap(find.widgetWithText(NavigationDestination, 'Painel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar no painel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('admin-username')), 'a');
    await tester.enterText(find.byKey(const Key('admin-password')), 'b');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Entrar no painel'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('admin-username')), findsNothing);
    expect(find.byTooltip('Abrir menu'), findsOneWidget);
    expect(logins, 1);
  });

  testWidgets('o consentimento registra a sessão do app na API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chamadas = <String>[];
    final apiClient = DsmApiClient(
      baseUri: Uri.parse('https://api.example.test'),
      client: MockClient((request) async {
        chamadas.add('${request.url.path} ${request.body}');
        if (request.url.path == '/api/v1/telemetry/session') {
          return http.Response(
            jsonEncode({
              'session_id': 's1',
              'session_token': 'tk',
              'expires_at': '2026-12-08T00:00:00Z',
            }),
            201,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response(
          '{}',
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(_app(apiClient: apiClient));
    await tester.tap(find.byTooltip('Privacidade e sensores'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Autorizo o envio dos sensores descritos acima.'),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(FilledButton, 'Autorizar uso dos sensores'),
    );
    await tester.pumpAndSettle();

    expect(chamadas, [
      '/api/v1/telemetry/session {"platform":"Android"}',
      '/api/v1/telemetry/session/consent {"granted":true}',
    ]);

    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Revogar consentimento'),
    );
    await tester.pumpAndSettle();

    expect(chamadas.skip(2), [
      '/api/v1/telemetry/session/consent {"granted":false}',
      '/api/v1/telemetry/session/end ',
    ]);
  });

  testWidgets('keeps the admin dashboard closed when login is rejected', (
    WidgetTester tester,
  ) async {
    final apiClient = DsmApiClient(
      baseUri: Uri.parse('https://api.example.test'),
      client: MockClient(
        (_) async => http.Response(
          '{"detail":"Credenciais inválidas."}',
          401,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        apiClient: apiClient,
        catalogService: _catalogService(),
        conteudoService: _conteudoService(),
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

    await tester.tap(find.widgetWithText(NavigationDestination, 'Painel'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar no painel'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('admin-username')), 'admin');
    await tester.enterText(find.byKey(const Key('admin-password')), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Entrar'));
    await tester.pumpAndSettle();

    expect(find.text('Credenciais inválidas.'), findsOneWidget);
    expect(find.text('Usuários ativos'), findsNothing);
  });
}

DsmConectaApp _app({DsmApiClient? apiClient}) {
  return DsmConectaApp(
    onConsentChanged: (_) async {},
    apiClient: apiClient,
    catalogService: _catalogService(),
    conteudoService: _conteudoService(),
    telemetryService: TelemetryService(transport: _TestTelemetryTransport()),
  );
}

CatalogService _catalogService() {
  return CatalogService(
    client: MockClient((request) async {
      if (request.url.path == '/api/v1/course/curriculum') {
        return http.Response(
          '''
          [
            {
              "semester": 1,
              "subjects": [
                {"name": "Algoritmos e Lógica de Programação"},
                {"name": "Desenvolvimento Web I"}
              ]
            }
          ]
          ''',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/api/v1/events') {
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    }),
    baseUrl: 'http://api.teste',
  );
}

ConteudoService _conteudoService() {
  return ConteudoService(
    client: MockClient(
      (_) async => http.Response(
        '[]',
        200,
        headers: {'content-type': 'application/json'},
      ),
    ),
    baseUrl: 'http://api.teste',
  );
}

class _TestTelemetryTransport implements TelemetryTransport {
  final topicos = <String>[];

  @override
  Future<void> connect() async {}

  @override
  Future<void> publish(String topic, String payload) async =>
      topicos.add(topic);

  @override
  Future<void> close() async {}
}
