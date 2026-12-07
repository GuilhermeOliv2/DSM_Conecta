import 'dart:convert';

import 'package:dsm_conecta/main.dart';
import 'package:dsm_conecta/services/catalog_service.dart';
import 'package:dsm_conecta/services/conteudo_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object?> _item(int n, String titulo) => {
  'id': '$n',
  'title': titulo,
  'description': 'Descrição $n',
  'category': 'evento',
  'image_url': null,
};

ConteudoService _servico(List<Map<String, Object?>> itens, {int status = 200}) {
  return ConteudoService(
    client: MockClient(
      (_) async => http.Response.bytes(utf8.encode(jsonEncode(itens)), status),
    ),
    baseUrl: 'http://api.teste',
  );
}

final _quatro = [
  _item(1, 'Open Day'),
  _item(2, 'Vestibular'),
  _item(3, 'Palestra Mobile'),
  _item(4, 'Semana de Tecnologia'),
];

Future<void> _abrir(
  WidgetTester tester,
  ConteudoService servico, {
  Size tamanho = const Size(412, 900),
}) async {
  tester.view.physicalSize = tamanho;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    DsmConectaApp(
      conteudoService: servico,
      catalogService: _catalogService(),
      onConsentChanged: (_) async {},
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tocar(WidgetTester tester, Finder alvo) async {
  await tester.ensureVisible(alvo);
  await tester.pumpAndSettle();
  await tester.tap(alvo);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('mostra a chamada do curso e três destaques', (tester) async {
    await _abrir(tester, _servico(_quatro));

    expect(find.text('Conhecer o curso'), findsOneWidget);
    expect(find.text('Open Day'), findsOneWidget);
    expect(find.text('Palestra Mobile'), findsOneWidget);
    expect(find.text('Semana de Tecnologia'), findsNothing);
  });

  testWidgets('a chamada mostra a foto em celular e tela larga', (
    tester,
  ) async {
    for (final tamanho in const [Size(360, 740), Size(1280, 800)]) {
      await _abrir(tester, _servico([]), tamanho: tamanho);

      expect(
        find.image(const AssetImage('assets/images/chamada.png')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Ver todos mostra os demais destaques', (tester) async {
    await _abrir(tester, _servico(_quatro));

    await _tocar(tester, find.text('Ver todos'));

    expect(find.text('Semana de Tecnologia'), findsOneWidget);
  });

  testWidgets('a busca filtra os destaques', (tester) async {
    await _abrir(tester, _servico(_quatro));

    await tester.enterText(find.byType(TextField), 'semana');
    await tester.pumpAndSettle();

    expect(find.text('Semana de Tecnologia'), findsOneWidget);
    expect(find.text('Open Day'), findsNothing);
  });

  testWidgets('avisa quando não há conteúdo', (tester) async {
    await _abrir(tester, _servico([]));

    expect(find.text('Nenhum destaque por enquanto.'), findsOneWidget);
  });

  testWidgets('em caso de erro oferece tentar de novo', (tester) async {
    var chamadas = 0;
    final servico = ConteudoService(
      client: MockClient((_) async {
        chamadas++;
        return http.Response(
          chamadas == 1 ? 'x' : '[]',
          chamadas == 1 ? 500 : 200,
        );
      }),
      baseUrl: 'http://api.teste',
    );
    await _abrir(tester, servico);

    await _tocar(tester, find.text('Tentar de novo'));

    expect(find.text('Nenhum destaque por enquanto.'), findsOneWidget);
  });

  testWidgets('Conhecer o curso abre os cursos da API', (tester) async {
    await _abrir(tester, _servico([]));

    await _tocar(tester, find.text('Conhecer o curso'));

    expect(find.text('Disciplinas DSM'), findsOneWidget);
    expect(find.text('Algoritmos e Lógica de Programação'), findsOneWidget);
  });

  testWidgets('tocar em uma disciplina abre sua tela de detalhes', (
    tester,
  ) async {
    await _abrir(tester, _servico([]));
    await _tocar(tester, find.widgetWithText(NavigationDestination, 'Cursos'));
    await _tocar(tester, find.text('Algoritmos e Lógica de Programação'));

    expect(find.text('Sobre a disciplina'), findsOneWidget);
    expect(find.text('Sobre a matéria'), findsOneWidget);
    expect(
      find.textContaining('resolução estruturada de problemas'),
      findsOneWidget,
    );
    expect(find.text('1º semestre'), findsOneWidget);
    expect(find.textContaining('pseudocódigo e fluxogramas'), findsOneWidget);
  });

  testWidgets('a aba Painel leva ao login administrativo', (tester) async {
    await _abrir(tester, _servico([]));

    await _tocar(tester, find.widgetWithText(NavigationDestination, 'Painel'));

    expect(
      find.widgetWithText(FilledButton, 'Entrar no painel'),
      findsOneWidget,
    );
  });

  testWidgets('o app não tem mais a aba Perfil', (tester) async {
    await _abrir(tester, _servico([]));

    expect(find.widgetWithText(NavigationDestination, 'Perfil'), findsNothing);
  });

  testWidgets('tela larga usa menu lateral no lugar da barra inferior', (
    tester,
  ) async {
    await _abrir(tester, _servico(_quatro), tamanho: const Size(1280, 800));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('o consentimento continua valendo ao voltar para a tela', (
    tester,
  ) async {
    await _abrir(tester, _servico([]));
    final engrenagem = find.byTooltip('Privacidade e sensores');

    await _tocar(tester, engrenagem);
    expect(find.text('Consentimento para coleta'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Autorizo o envio dos sensores'),
      200,
      scrollable: find.byType(Scrollable),
    );
    await tester.tap(find.textContaining('Autorizo o envio dos sensores'));
    await tester.pump();
    await _tocar(
      tester,
      find.widgetWithText(FilledButton, 'Autorizar uso dos sensores'),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tocar(tester, engrenagem);
    await tester.scrollUntilVisible(
      find.textContaining('Consentimento concedido'),
      200,
      scrollable: find.byType(Scrollable),
    );

    expect(
      find.text(
        'Consentimento concedido. A integração dos sensores poderá ser iniciada.',
        skipOffstage: false,
      ),
      findsOneWidget,
    );
  });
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
                {"name": "Algoritmos e Lógica de Programação"}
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
