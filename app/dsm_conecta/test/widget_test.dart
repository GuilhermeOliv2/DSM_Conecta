import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dsm_conecta/main.dart';
import 'package:dsm_conecta/services/telemetry_service.dart';

void main() {
  testWidgets('painel administrativo oferece acesso por token', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

    await tester.tap(find.text('Painel'));
    await tester.pumpAndSettle();

    expect(find.text('Painel de métricas'), findsOneWidget);
    expect(find.text('Token administrativo'), findsOneWidget);
    expect(find.text('Janela'), findsOneWidget);
  });

  testWidgets('requires explicit consent before enabling sensors', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      DsmConectaApp(
        onConsentChanged: (_) async {},
        telemetryService: TelemetryService(
          transport: _TestTelemetryTransport(),
        ),
      ),
    );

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

    await tester.tap(
      find.text('Li e compreendi quais dados poderão ser coletados.'),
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
}

class _TestTelemetryTransport implements TelemetryTransport {
  @override
  Future<void> connect() async {}

  @override
  Future<void> publish(String topic, String payload) async {}

  @override
  Future<void> close() async {}
}
