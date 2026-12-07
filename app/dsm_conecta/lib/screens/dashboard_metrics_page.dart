import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/dashboard_metrics.dart';
import '../services/metrics_service.dart';

class DashboardMetricsPage extends StatefulWidget {
  const DashboardMetricsPage({super.key});

  @override
  State<DashboardMetricsPage> createState() => _DashboardMetricsPageState();
}

class _DashboardMetricsPageState extends State<DashboardMetricsPage> {
  final _tokenController = TextEditingController();
  final _metricsService = MetricsService();
  Timer? _timer;
  DashboardMetrics? _metrics;
  bool _loading = false;
  bool _connected = false;
  String? _error;
  int _windowMinutes = 5;

  @override
  void dispose() {
    _timer?.cancel();
    _tokenController.dispose();
    _metricsService.dispose();
    super.dispose();
  }

  Future<void> _loadMetrics() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty) {
      setState(() {
        _timer?.cancel();
        _connected = false;
        _error = 'Informe o token administrativo.';
      });
      return;
    }

    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final metrics = await _metricsService.getSummary(
        token: token,
        windowMinutes: _windowMinutes,
      );
      if (!mounted) return;
      setState(() {
        _metrics = metrics;
        _connected = true;
        _loading = false;
      });
    } on MetricsApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _connected = false;
        _loading = false;
        _error = error.toString();
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _connected = false;
        _loading = false;
        _error =
            'Não foi possível conectar à API. Verifique o endereço e a rede.';
      });
    }
  }

  void _startUpdates() {
    _timer?.cancel();
    unawaited(_loadMetrics());
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      unawaited(_loadMetrics());
    });
  }

  @override
  Widget build(BuildContext context) {
    final metrics = _metrics;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Painel de métricas'),
        actions: [
          IconButton(
            tooltip: 'Atualizar agora',
            onPressed: _loading ? null : _loadMetrics,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Acesso administrativo',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _tokenController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        labelText: 'Token administrativo',
                        helperText: 'O token não é exibido ou armazenado.',
                      ),
                      onSubmitted: (_) => _startUpdates(),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            isExpanded: true,
                            initialValue: _windowMinutes,
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                              labelText: 'Janela',
                            ),
                            items: const [
                              DropdownMenuItem(value: 1, child: Text('1 min')),
                              DropdownMenuItem(value: 5, child: Text('5 min')),
                              DropdownMenuItem(
                                value: 15,
                                child: Text('15 min'),
                              ),
                              DropdownMenuItem(
                                value: 30,
                                child: Text('30 min'),
                              ),
                              DropdownMenuItem(
                                value: 60,
                                child: Text('60 min'),
                              ),
                            ],
                            onChanged: (value) {
                              if (value == null) return;
                              setState(() => _windowMinutes = value);
                              if (_connected) _startUpdates();
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.icon(
                          onPressed: _loading ? null : _startUpdates,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Conectar'),
                        ),
                      ],
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    if (_connected) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 10,
                            color: Colors.green.shade700,
                          ),
                          const SizedBox(width: 8),
                          const Text('Atualização ativa'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (metrics != null) ...[
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 700 ? 4 : 2;
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: constraints.maxWidth >= 700 ? 1.6 : 1.2,
                    children: [
                      _MetricCard(
                        title: 'Visitantes ativos',
                        value: '${metrics.activeVisitors}',
                        icon: Icons.people_outline,
                      ),
                      _MetricCard(
                        title: 'Presenças',
                        value: '${metrics.presences}',
                        icon: Icons.how_to_reg_outlined,
                      ),
                      _MetricCard(
                        title: 'Acessos',
                        value: '${metrics.analysis.windowAccesses}',
                        icon: Icons.touch_app_outlined,
                      ),
                      _MetricCard(
                        title: 'Janela',
                        value: '${metrics.windowSeconds ~/ 60} min',
                        icon: Icons.schedule_outlined,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              _AnomalyCard(analysis: metrics.analysis),
              const SizedBox(height: 8),
              _RankingCard(ranking: metrics.contentRanking),
              const SizedBox(height: 8),
              _QuizCard(distribution: metrics.quizDistribution),
              const SizedBox(height: 8),
              _PresenceCard(presences: metrics.presencesByEvent),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 8),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            Text(title, textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _AnomalyCard extends StatelessWidget {
  const _AnomalyCard({required this.analysis});

  final AccessAnalysis analysis;

  @override
  Widget build(BuildContext context) {
    final anomaly = analysis.anomalyDetected;
    final color = anomaly
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;

    return Card(
      child: ListTile(
        leading: Icon(
          anomaly ? Icons.warning_amber_outlined : Icons.check_circle_outline,
          color: color,
        ),
        title: Text(anomaly ? 'Alerta estatístico ativo' : 'Sem anomalia'),
        subtitle: Text(
          'Média: ${analysis.movingAverage.toStringAsFixed(2)} | '
          'Desvio: ${analysis.standardDeviation.toStringAsFixed(2)} | '
          'Limite: ${analysis.threshold.toStringAsFixed(2)}',
        ),
      ),
    );
  }
}

class _RankingCard extends StatelessWidget {
  const _RankingCard({required this.ranking});

  final List<ContentAccess> ranking;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Conteúdos mais acessados',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (ranking.isEmpty)
              const Text('Nenhum acesso registrado na janela.')
            else
              for (final item in ranking)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.content),
                  trailing: Text('${item.accesses}'),
                ),
          ],
        ),
      ),
    );
  }
}

class _QuizCard extends StatelessWidget {
  const _QuizCard({required this.distribution});

  final Map<String, int> distribution;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Distribuição do questionário',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (distribution.isEmpty)
              const Text('Nenhum resultado registrado na janela.')
            else
              for (final entry in distribution.entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.key),
                  trailing: Text('${entry.value}'),
                ),
          ],
        ),
      ),
    );
  }
}

class _PresenceCard extends StatelessWidget {
  const _PresenceCard({required this.presences});

  final List<EventPresence> presences;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Presenças por evento',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (presences.isEmpty)
              const Text('Nenhuma presença registrada na janela.')
            else
              for (final item in presences)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(item.eventId),
                  trailing: Text('${item.count}'),
                ),
          ],
        ),
      ),
    );
  }
}
