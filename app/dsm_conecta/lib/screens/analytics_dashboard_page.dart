import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/dsm_api_client.dart';

class AnalyticsDashboardPage extends StatelessWidget {
  const AnalyticsDashboardPage({
    super.key,
    required this.apiClient,
    required this.accessToken,
    this.onOpenSensors,
  });

  final DsmApiClient apiClient;
  final String accessToken;
  final VoidCallback? onOpenSensors;

  static const _red = Color(0xFFB10000);
  static const _darkRed = Color(0xFF77040B);
  static const _page = Color(0xFFFFF8F7);
  static const _border = Color(0xFFF1D8D6);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _page,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _DashboardHeader(
              onMenuPressed: () => _showNavigation(context),
              onSettingsPressed: () => _showMessage(
                context,
                'Configurações',
                'As configurações da conta ainda não estão disponíveis.',
              ),
            ),
            Expanded(
              child: _DashboardDataView(
                apiClient: apiClient,
                accessToken: accessToken,
                builder: (context, dashboardData) => LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 1120;
                    final metricColumns = constraints.maxWidth >= 900
                        ? 4
                        : constraints.maxWidth >= 600
                        ? 2
                        : 1;
                    final chartColumns = constraints.maxWidth >= 760 ? 2 : 1;

                    return SingleChildScrollView(
                      padding: EdgeInsets.all(wide ? 28 : 16),
                      child: wide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 292,
                                  child: _FeaturedPanel(
                                    compact: false,
                                    topScreens: dashboardData.topScreens,
                                  ),
                                ),
                                const SizedBox(width: 28),
                                Expanded(
                                  child: _DashboardMain(
                                    metricColumns: metricColumns,
                                    chartColumns: chartColumns,
                                    apiClient: apiClient,
                                    accessToken: accessToken,
                                    dashboardData: dashboardData,
                                    onProfilePressed: () => _showMessage(
                                      context,
                                      'Perfil',
                                      'As informações do perfil ainda não '
                                          'estão disponíveis.',
                                    ),
                                    onSupportPressed: () => _showMessage(
                                      context,
                                      'Suporte',
                                      'As opções de suporte ainda não estão '
                                          'disponíveis.',
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _DashboardMain(
                                  metricColumns: metricColumns,
                                  chartColumns: chartColumns,
                                  apiClient: apiClient,
                                  accessToken: accessToken,
                                  dashboardData: dashboardData,
                                  onProfilePressed: () => _showMessage(
                                    context,
                                    'Perfil',
                                    'As informações do perfil ainda não '
                                        'estão disponíveis.',
                                  ),
                                  onSupportPressed: () => _showMessage(
                                    context,
                                    'Suporte',
                                    'As opções de suporte ainda não estão '
                                        'disponíveis.',
                                  ),
                                ),
                                const SizedBox(height: 18),
                                _FeaturedPanel(
                                  compact: true,
                                  topScreens: dashboardData.topScreens,
                                ),
                              ],
                            ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showNavigation(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            const ListTile(
              title: Text(
                'DSM Conecta',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.school_outlined),
              title: const Text('Cursos'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showMessage(
                  context,
                  'Cursos',
                  'A área de cursos não faz parte deste painel.',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.event_outlined),
              title: const Text('Eventos'),
              onTap: () {
                Navigator.pop(sheetContext);
                _showMessage(
                  context,
                  'Eventos',
                  'Consulte os indicadores e os últimos eventos neste painel.',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.bar_chart),
              title: const Text('Análises'),
              selected: true,
              onTap: () => Navigator.pop(sheetContext),
            ),
            ListTile(
              leading: const Icon(Icons.sensors_outlined),
              title: const Text('Uso dos sensores'),
              onTap: () {
                Navigator.pop(sheetContext);
                Navigator.maybePop(context).whenComplete(() {
                  if (onOpenSensors != null && context.mounted) {
                    onOpenSensors!();
                  }
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  static void _showMessage(BuildContext context, String title, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$title: $message'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}

class _DashboardDataView extends StatefulWidget {
  const _DashboardDataView({
    required this.apiClient,
    required this.accessToken,
    required this.builder,
  });

  final DsmApiClient apiClient;
  final String accessToken;
  final Widget Function(BuildContext, DashboardData) builder;

  @override
  State<_DashboardDataView> createState() => _DashboardDataViewState();
}

class _DashboardDataViewState extends State<_DashboardDataView> {
  late Future<DashboardData> _dashboard;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(_loadDashboard);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _loadDashboard() {
    _dashboard = widget.apiClient.fetchDashboard(
      accessToken: widget.accessToken,
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DashboardData>(
      future: _dashboard,
      builder: (context, snapshot) {
        if (snapshot.hasData) return widget.builder(context, snapshot.data!);
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Não foi possível carregar os dados: ${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => setState(_loadDashboard),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          );
        }
        return const Center(child: CircularProgressIndicator());
      },
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.onMenuPressed,
    required this.onSettingsPressed,
  });

  final VoidCallback onMenuPressed;
  final VoidCallback onSettingsPressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        final height = compact
            ? 58.0
            : math.max(48.0, constraints.maxWidth * 51 / 1440);

        return SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFFFFFFFF)),
              Positioned(
                left: 52,
                top: 0,
                bottom: 0,
                child: Center(
                  child: RichText(
                    text: const TextSpan(
                      style: TextStyle(
                        fontSize: 16,
                        height: 1.05,
                        fontWeight: FontWeight.w800,
                      ),
                      children: [
                        TextSpan(
                          text: 'DSM\n',
                          style: TextStyle(color: AnalyticsDashboardPage._red),
                        ),
                        TextSpan(
                          text: 'Conecta',
                          style: TextStyle(color: Colors.black),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: compact ? 4 : 2,
                top: 0,
                bottom: 0,
                child: IconButton(
                  tooltip: 'Abrir menu',
                  onPressed: onMenuPressed,
                  icon: const Icon(Icons.menu, color: Colors.black87),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              Positioned(
                right: compact ? 4 : 2,
                top: 0,
                bottom: 0,
                child: IconButton(
                  tooltip: 'Configurações',
                  onPressed: onSettingsPressed,
                  icon: const Icon(
                    Icons.settings_outlined,
                    color: Colors.black87,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardMain extends StatelessWidget {
  const _DashboardMain({
    required this.metricColumns,
    required this.chartColumns,
    required this.apiClient,
    required this.accessToken,
    required this.dashboardData,
    required this.onProfilePressed,
    required this.onSupportPressed,
  });

  final int metricColumns;
  final int chartColumns;
  final DsmApiClient apiClient;
  final String accessToken;
  final DashboardData dashboardData;
  final VoidCallback onProfilePressed;
  final VoidCallback onSupportPressed;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 8,
            children: [
              _QuickAction(
                icon: Icons.person_outline,
                label: 'Perfil',
                onPressed: onProfilePressed,
              ),
              _QuickAction(
                icon: Icons.headset_mic_outlined,
                label: 'Suporte',
                onPressed: onSupportPressed,
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        _MetricsGrid(crossAxisCount: metricColumns, data: dashboardData),
        const SizedBox(height: 20),
        Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Indicadores do aplicativo nos últimos '
            '${dashboardData.windowDays} dias, consultados no banco.',
            style: TextStyle(fontSize: 12, color: Color(0xFF665A5A)),
          ),
        ),
        _DashboardCharts(
          crossAxisCount: chartColumns,
          apiClient: apiClient,
          accessToken: accessToken,
          dashboardData: dashboardData,
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFFFF3F2),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: AnalyticsDashboardPage._darkRed),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  color: AnalyticsDashboardPage._darkRed,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricsGrid extends StatelessWidget {
  const _MetricsGrid({required this.crossAxisCount, required this.data});

  final int crossAxisCount;
  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final aspectRatio = switch (crossAxisCount) {
      4 => 2.3,
      2 => 3.1,
      _ => 3.4,
    };

    final metrics = [
      _MetricData(
        label: 'Usuários conectados',
        value: '${data.activeUsers}',
        subtitle: 'agora',
        icon: 'assets/icons/grupo-pessoas.svg',
      ),
      _MetricData(
        label: 'Eventos registrados',
        value: '${data.totalEvents}',
        subtitle: 'últimos ${data.windowDays} dias',
        icon: 'assets/icons/acessos-barras.svg',
      ),
      _MetricData(
        label: 'Sessões com atividade',
        value: '${data.uniqueSessions}',
        subtitle: 'últimos ${data.windowDays} dias',
        icon: 'assets/icons/monitor.svg',
      ),
      _MetricData(
        label: 'Leituras dos sensores',
        value: '${data.sensorReadings}',
        subtitle: 'últimos ${data.windowDays} dias',
        icon: 'assets/icons/usuarios-conectados.svg',
      ),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: metrics.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: aspectRatio,
      ),
      itemBuilder: (context, index) => _MetricCard(data: metrics[index]),
    );
  }
}

class _MetricData {
  const _MetricData({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
  });

  final String label;
  final String value;
  final String subtitle;
  final String icon;
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.data});

  final _MetricData data;

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          SvgPicture.asset(data.icon, width: 46, height: 46),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  data.value,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  data.subtitle,
                  maxLines: 1,
                  style: const TextStyle(
                    color: Color(0xFF665A5A),
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardCharts extends StatelessWidget {
  const _DashboardCharts({
    required this.crossAxisCount,
    required this.apiClient,
    required this.accessToken,
    required this.dashboardData,
  });

  final int crossAxisCount;
  final DsmApiClient apiClient;
  final String accessToken;
  final DashboardData dashboardData;

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: crossAxisCount,
      crossAxisSpacing: 18,
      mainAxisSpacing: 18,
      childAspectRatio: crossAxisCount == 1 ? 1.75 : 1.7,
      children: [
        _RemoteChart(
          title: 'Usuários ativos',
          chart: 'active-users',
          apiClient: apiClient,
          accessToken: accessToken,
          windowDays: dashboardData.windowDays,
          refreshAt: dashboardData.generatedAt,
        ),
        _RemoteChart(
          title: 'Plataformas',
          chart: 'platforms',
          apiClient: apiClient,
          accessToken: accessToken,
          windowDays: dashboardData.windowDays,
          refreshAt: dashboardData.generatedAt,
        ),
        _EventsCard(recentEvents: dashboardData.recentEvents),
        _RemoteChart(
          title: 'Leituras dos sensores',
          chart: 'sensor-readings',
          apiClient: apiClient,
          accessToken: accessToken,
          windowDays: dashboardData.windowDays,
          refreshAt: dashboardData.generatedAt,
        ),
      ],
    );
  }
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFDFEFEFE),
        border: Border.all(color: AnalyticsDashboardPage._border),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x126F161B),
            blurRadius: 7,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _CardHeading extends StatelessWidget {
  const _CardHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _RemoteChart extends StatefulWidget {
  const _RemoteChart({
    required this.title,
    required this.chart,
    required this.apiClient,
    required this.accessToken,
    required this.windowDays,
    required this.refreshAt,
  });

  final String title;
  final String chart;
  final DsmApiClient apiClient;
  final String accessToken;
  final int windowDays;
  final DateTime refreshAt;

  @override
  State<_RemoteChart> createState() => _RemoteChartState();
}

class _RemoteChartState extends State<_RemoteChart> {
  late Future<Uint8List> _image;

  @override
  void initState() {
    super.initState();
    _loadImage();
  }

  @override
  void didUpdateWidget(covariant _RemoteChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accessToken != widget.accessToken ||
        oldWidget.chart != widget.chart ||
        oldWidget.windowDays != widget.windowDays ||
        oldWidget.refreshAt != widget.refreshAt) {
      _loadImage();
    }
  }

  void _loadImage() {
    _image = widget.apiClient.fetchChart(
      accessToken: widget.accessToken,
      chart: widget.chart,
      windowDays: widget.windowDays,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 12),
      child: Column(
        children: [
          _CardHeading(title: widget.title),
          const SizedBox(height: 9),
          Expanded(
            child: FutureBuilder<Uint8List>(
              future: _image,
              builder: (context, snapshot) {
                if (snapshot.hasData) {
                  return Image.memory(
                    snapshot.data!,
                    key: Key('chart-${widget.chart}'),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        _chartError('A imagem recebida não pôde ser exibida.'),
                  );
                }
                if (snapshot.hasError) {
                  return _chartError(snapshot.error.toString());
                }
                return const Center(child: CircularProgressIndicator());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartError(String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(_loadImage),
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}

class _EventsCard extends StatelessWidget {
  const _EventsCard({required this.recentEvents});

  final List<DashboardRecentEvent> recentEvents;

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      padding: const EdgeInsets.fromLTRB(17, 15, 17, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardHeading(title: 'Últimos eventos:'),
          const SizedBox(height: 12),
          Expanded(
            child: recentEvents.isEmpty
                ? const Center(
                    child: Text(
                      'Nenhum evento registrado pelo aplicativo.',
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.separated(
                    itemCount: recentEvents.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final event = recentEvents[index];
                      final screen = event.screen;
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          screen ??
                              (event.category == 'sensor'
                                  ? 'Leitura dos sensores'
                                  : _eventCategoryLabel(event.category)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          '${_eventCategoryLabel(event.category)} • '
                          '${_formatEventDate(event.occurredAt)}'
                          '${_sensorReadingLabel(event.sensorData)}',
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _FeaturedPanel extends StatelessWidget {
  const _FeaturedPanel({required this.compact, required this.topScreens});

  final bool compact;
  final List<DashboardTopScreen> topScreens;

  @override
  Widget build(BuildContext context) {
    return _DashboardCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Telas mais acessadas',
            style: TextStyle(
              fontSize: compact ? 14 : 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          if (topScreens.isEmpty)
            const Text('Sem interações registradas no período.')
          else
            for (var index = 0; index < topScreens.length; index++)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 15, child: Text('${index + 1}')),
                title: Text(
                  topScreens[index].screen,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text('${topScreens[index].accessCount}'),
              ),
        ],
      ),
    );
  }
}

String _eventCategoryLabel(String category) => switch (category) {
  'interacao' => 'Interação',
  'quiz' => 'Quiz',
  'presenca' => 'Presença',
  'sensor' => 'Sensor',
  _ => category,
};

String _formatEventDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/${local.year} $hour:$minute';
}

String _sensorReadingLabel(Map<String, dynamic>? data) {
  if (data == null) return '';
  final values = <String>[];
  final lux = data['lux'];
  if (lux is num) values.add('$lux lux');
  final axes = [
    data['accelerometer_x'],
    data['accelerometer_y'],
    data['accelerometer_z'],
  ];
  if (axes.any((axis) => axis is num)) {
    values.add(
      'movimento ${axes.map((axis) => axis is num ? axis.toStringAsFixed(1) : '-').join(', ')} m/s²',
    );
  }
  return values.isEmpty ? '' : ' • ${values.join(' • ')}';
}
