import 'package:material_ui/material_ui.dart';

import '../../models/destaque.dart';
import '../../services/conteudo_service.dart';
import '../../theme/tema.dart';

const _destaquesNaHome = 3;

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.servico,
    required this.onConhecerCurso,
  });

  final ConteudoService servico;
  final VoidCallback onConhecerCurso;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Future<List<Destaque>> _destaques;
  String _busca = '';
  bool _verTodos = false;

  @override
  void initState() {
    super.initState();
    _destaques = widget.servico.listar();
  }

  void _recarregar() {
    setState(() {
      _destaques = widget.servico.listar();
    });
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Chamada(onConhecerCurso: widget.onConhecerCurso),
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  onChanged: (texto) => setState(() => _busca = texto),
                  decoration: const InputDecoration(
                    hintText: 'Buscando algo em específico?',
                    suffixIcon: Icon(Icons.search),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              FutureBuilder<List<Destaque>>(
                future: _destaques,
                builder: (context, estado) {
                  if (estado.connectionState != ConnectionState.done) {
                    return const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (estado.hasError) {
                    return _Aviso(
                      'Não foi possível carregar os destaques.',
                      acao: TextButton(
                        onPressed: _recarregar,
                        child: const Text('Tentar de novo'),
                      ),
                    );
                  }
                  return _lista(estado.data!);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _lista(List<Destaque> todos) {
    if (todos.isEmpty) return const _Aviso('Nenhum destaque por enquanto.');

    final termo = _busca.trim().toLowerCase();
    final buscando = termo.isNotEmpty;
    final encontrados = [
      for (final d in todos)
        if ('${d.titulo} ${d.descricao}'.toLowerCase().contains(termo)) d,
    ];
    final visiveis = buscando || _verTodos
        ? encontrados
        : encontrados.take(_destaquesNaHome).toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Destaques:'),
              if (!buscando && todos.length > _destaquesNaHome)
                TextButton(
                  onPressed: () => setState(() => _verTodos = !_verTodos),
                  child: Text(_verTodos ? 'Ver menos' : 'Ver todos'),
                ),
            ],
          ),
          if (visiveis.isEmpty) const _Aviso('Nada encontrado.'),
          LayoutBuilder(
            builder: (context, limites) {
              final colunas = limites.maxWidth >= 700 ? 2 : 1;
              final largura = (limites.maxWidth - 12 * (colunas - 1)) / colunas;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final d in visiveis)
                    SizedBox(width: largura, child: _CartaoDestaque(d)),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Chamada extends StatelessWidget {
  const _Chamada({required this.onConhecerCurso});

  final VoidCallback onConhecerCurso;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, limites) {
        final largo = limites.maxWidth >= 700;
        final foto = Image.asset(
          'assets/images/chamada.png',
          fit: BoxFit.cover,
          alignment: Alignment.centerRight,
          excludeFromSemantics: true,
        );
        return Stack(
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFDF8F7), Color(0xFFF6E3E0)],
                  ),
                ),
              ),
            ),
            if (largo)
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: 530,
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (area) => const LinearGradient(
                    colors: [Colors.transparent, Colors.black],
                    stops: [0, 0.35],
                  ).createShader(area),
                  child: foto,
                ),
              )
            else
              Positioned.fill(child: foto),
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: largo ? 340 : 264),
              child: SizedBox(
                width: largo ? 440 : limites.maxWidth * 0.54,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(largo ? 32 : 12, 24, 4, 24),
                  child: _texto(largo),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _texto(bool largo) {
    final alinhamento = largo ? TextAlign.start : TextAlign.center;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: largo
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        Text.rich(
          TextSpan(
            style: TextStyle(
              fontSize: largo ? 34 : 21,
              height: 1.15,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
            text: 'Seu futuro\ncomeça com\nescolhas\n',
            children: const [
              TextSpan(
                text: 'Inteligentes',
                style: TextStyle(color: vermelho),
              ),
            ],
          ),
          textAlign: alinhamento,
        ),
        const SizedBox(height: 12),
        Text(
          'Veja o que está incluso no curso de Desenvolvimento de '
          'Software Multiplataforma',
          textAlign: alinhamento,
          style: TextStyle(fontSize: largo ? 15 : 12),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onConhecerCurso,
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16),
          ),
          child: const Text('Conhecer o curso'),
        ),
      ],
    );
  }
}

class _CartaoDestaque extends StatelessWidget {
  const _CartaoDestaque(this.destaque);

  final Destaque destaque;

  @override
  Widget build(BuildContext context) {
    const semImagem = ColoredBox(color: vinho);
    final url = destaque.imagemUrl;
    return Card(
      color: Colors.white,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox.square(
                dimension: 70,
                child: url == null
                    ? semImagem
                    : Image.network(
                        url,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => semImagem,
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    destaque.titulo,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    destaque.descricao,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto, {this.acao});

  final String texto;
  final Widget? acao;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(children: [Text(texto), ?acao]),
    );
  }
}
