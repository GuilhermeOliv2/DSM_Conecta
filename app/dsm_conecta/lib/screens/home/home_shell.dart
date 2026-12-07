import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../courses_page.dart';
import '../events_page.dart';
import '../../services/catalog_service.dart';
import '../../services/conteudo_service.dart';
import '../../theme/tema.dart';
import 'home_page.dart';

const _larguraDeTelaLarga = 900.0;

const _abas = [
  (nome: 'Início', icone: Icons.home_outlined, ativo: Icons.home),
  (nome: 'Cursos', icone: Icons.menu_book_outlined, ativo: Icons.menu_book),
  (nome: 'Eventos', icone: Icons.event_outlined, ativo: Icons.event),
  (nome: 'Painel', icone: Icons.dashboard_outlined, ativo: Icons.dashboard),
  (nome: 'Perfil', icone: Icons.person_outline, ativo: Icons.person),
];

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.servico,
    required this.catalogService,
    required this.onAbrirPrivacidade,
    required this.onAbrirPainel,
    required this.onNavigation,
  });

  final ConteudoService servico;
  final CatalogService catalogService;
  final void Function(BuildContext) onAbrirPrivacidade;
  final Future<void> Function(BuildContext, void Function(int)) onAbrirPainel;
  final Future<void> Function(String) onNavigation;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    unawaited(widget.onNavigation('inicio'));
  }

  void _irPara(int aba) {
    if (aba == _aba) return;
    setState(() => _aba = aba);
    unawaited(
      widget.onNavigation(switch (aba) {
        0 => 'inicio',
        1 => 'cursos',
        2 => 'eventos',
        3 => 'painel',
        _ => 'perfil',
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final larga = MediaQuery.sizeOf(context).width >= _larguraDeTelaLarga;
    final conteudo = IndexedStack(
      index: _aba,
      children: [
        HomePage(servico: widget.servico, onConhecerCurso: () => _irPara(1)),
        CoursesPage(service: widget.catalogService),
        EventsPage(service: widget.catalogService),
        _EntradaPainel(onEntrar: (c) => widget.onAbrirPainel(c, _irPara)),
        const _EmConstrucao('Tela de perfil em construção.'),
      ],
    );

    return Scaffold(
      appBar: _aba == 1 || _aba == 2
          ? null
          : AppBar(
              title: const Text.rich(
                TextSpan(
                  text: 'DSM ',
                  style: TextStyle(
                    color: vermelho,
                    fontWeight: FontWeight.bold,
                  ),
                  children: [
                    TextSpan(
                      text: 'Conecta',
                      style: TextStyle(color: Colors.black),
                    ),
                  ],
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'Privacidade e sensores',
                  icon: const Icon(Icons.settings_outlined),
                  onPressed: () => widget.onAbrirPrivacidade(context),
                ),
              ],
            ),
      drawer: larga
          ? null
          : Drawer(
              child: Builder(
                builder: (context) => ListView(
                  children: [
                    for (final (i, aba) in _abas.indexed)
                      ListTile(
                        leading: Icon(aba.icone),
                        title: Text(aba.nome),
                        selected: i == _aba,
                        onTap: () {
                          Navigator.pop(context);
                          _irPara(i);
                        },
                      ),
                  ],
                ),
              ),
            ),
      body: larga
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _aba,
                  onDestinationSelected: _irPara,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final aba in _abas)
                      NavigationRailDestination(
                        icon: Icon(aba.icone),
                        selectedIcon: Icon(aba.ativo),
                        label: Text(aba.nome),
                      ),
                  ],
                ),
                Expanded(child: conteudo),
              ],
            )
          : conteudo,
      bottomNavigationBar: larga
          ? null
          : NavigationBar(
              selectedIndex: _aba,
              onDestinationSelected: _irPara,
              destinations: [
                for (final aba in _abas)
                  NavigationDestination(
                    icon: Icon(aba.icone),
                    selectedIcon: Icon(aba.ativo),
                    label: aba.nome,
                  ),
              ],
            ),
    );
  }
}

class _EntradaPainel extends StatelessWidget {
  const _EntradaPainel({required this.onEntrar});

  final Future<void> Function(BuildContext) onEntrar;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline, size: 48, color: vinho),
            const SizedBox(height: 12),
            const Text(
              'Área da coordenação, com métricas de acesso e dos sensores.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => onEntrar(context),
              child: const Text('Entrar no painel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmConstrucao extends StatelessWidget {
  const _EmConstrucao(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Center(child: Text(texto));
}
