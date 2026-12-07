import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dsm_conecta/main.dart';
import 'package:dsm_conecta/services/catalog_service.dart';
import 'package:dsm_conecta/services/conteudo_service.dart';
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

  testWidgets('painel de métricas usa o endpoint da API principal', (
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

    await tester.tap(find.widgetWithText(NavigationDestination, 'Painel'));
    await tester.pumpAndSettle();
    expect(find.text('Painel de métricas'), findsOneWidget);
    expect(find.text('Token administrativo'), findsOneWidget);
  });
}

CatalogService _catalogService() {
  return CatalogService(
    client: MockClient((request) async {
      if (request.url.path == '/course/curriculum') {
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
      if (request.url.path == '/events') {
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
  @override
  Future<void> connect() async {}

  @override
  Future<void> publish(String topic, String payload) async {}

  @override
  Future<void> close() async {}
}
