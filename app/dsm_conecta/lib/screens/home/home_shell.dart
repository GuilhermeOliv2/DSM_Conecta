import 'package:material_ui/material_ui.dart';

import '../../services/conteudo_service.dart';
import '../../theme/tema.dart';
import 'home_page.dart';

const _larguraDeTelaLarga = 900.0;

const _abas = [
  (nome: 'Início', icone: Icons.home_outlined, ativo: Icons.home),
  (nome: 'Cursos', icone: Icons.menu_book_outlined, ativo: Icons.menu_book),
  (nome: 'Eventos', icone: Icons.event_outlined, ativo: Icons.event),
  (nome: 'Perfil', icone: Icons.person_outline, ativo: Icons.person),
];

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.servico,
    required this.onAbrirPrivacidade,
    this.onAbrirPainel,
  });

  final ConteudoService servico;
  final void Function(BuildContext) onAbrirPrivacidade;
  final void Function(BuildContext)? onAbrirPainel;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _aba = 0;

  void _irPara(int aba) => setState(() => _aba = aba);

  @override
  Widget build(BuildContext context) {
    final larga = MediaQuery.sizeOf(context).width >= _larguraDeTelaLarga;
    final conteudo = IndexedStack(
      index: _aba,
      children: [
        HomePage(servico: widget.servico, onConhecerCurso: () => _irPara(1)),
        const _EmConstrucao('Tela de cursos em construção.'),
        const _EmConstrucao('Tela de eventos em construção.'),
        const _EmConstrucao('Tela de perfil em construção.'),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text.rich(
          TextSpan(
            text: 'DSM ',
            style: TextStyle(color: vermelho, fontWeight: FontWeight.bold),
            children: [
              TextSpan(
                text: 'Conecta',
                style: TextStyle(color: Colors.black),
              ),
            ],
          ),
        ),
        actions: [
          if (widget.onAbrirPainel != null)
            IconButton(
              tooltip: 'Abrir painel de análises',
              icon: const Icon(Icons.analytics_outlined),
              onPressed: () => widget.onAbrirPainel!(context),
            ),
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

class _EmConstrucao extends StatelessWidget {
  const _EmConstrucao(this.texto);

  final String texto;

  @override
  Widget build(BuildContext context) => Center(child: Text(texto));
}
