import 'package:material_ui/material_ui.dart';

import '../models/event_item.dart';
import '../services/catalog_service.dart';

class EventsPage extends StatefulWidget {
  const EventsPage({super.key, this.service});

  final CatalogService? service;

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  late final CatalogService _service;
  late final bool _ownsService;
  late Future<List<EventItem>> _events;
  bool _showUpcoming = true;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? CatalogService();
    _events = _service.getEvents();
  }

  @override
  void dispose() {
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _events = _service.getEvents());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          onPressed: () {},
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
        ),
        title: const Text(
          'Eventos',
          style: TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w800,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Atualizar eventos',
            onPressed: _reload,
            icon: const Icon(Icons.refresh, color: Colors.black87),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<List<EventItem>>(
          future: _events,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return _EventMessage(
                icon: Icons.cloud_off_outlined,
                message:
                    'Não foi possível carregar os eventos: ${snapshot.error}',
                action: TextButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar novamente'),
                ),
              );
            }

            final today = DateUtils.dateOnly(DateTime.now());
            final allEvents = [...?snapshot.data]
              ..sort(
                (first, second) => first.startDate.compareTo(second.startDate),
              );
            final visibleEvents = allEvents.where((event) {
              final isUpcoming = !DateUtils.dateOnly(event.startDate)
                  .isBefore(today);
              return isUpcoming == _showUpcoming;
            }).toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _EventFilter(
                  showUpcoming: _showUpcoming,
                  onChanged: (value) => setState(() => _showUpcoming = value),
                ),
                const SizedBox(height: 20),
                if (allEvents.isEmpty)
                  const _EventMessage(
                    icon: Icons.event_busy_outlined,
                    message:
                        'Ainda não há eventos cadastrados. Volte mais tarde '
                        'para conferir a agenda do DSM.',
                  )
                else if (visibleEvents.isEmpty)
                  _EventMessage(
                    icon: _showUpcoming
                        ? Icons.event_available_outlined
                        : Icons.history,
                    message: _showUpcoming
                        ? 'Não há próximos eventos cadastrados.'
                        : 'Não há eventos passados cadastrados.',
                  )
                else
                  for (final monthGroup in _groupByMonth(visibleEvents)) ...[
                    _MonthTitle(_monthLabel(monthGroup.key)),
                    const SizedBox(height: 10),
                    for (final event in monthGroup.value)
                      _EventCard(
                        day: event.startDate.day.toString().padLeft(2, '0'),
                        month: _monthAbbreviation(event.startDate.month),
                        title: event.title,
                        subtitle: _categoryLabel(event.category),
                        details: _dateDetails(event.startDate),
                        location: event.location ?? event.description ?? '',
                      ),
                    const SizedBox(height: 8),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  List<MapEntry<DateTime, List<EventItem>>> _groupByMonth(
    List<EventItem> events,
  ) {
    final grouped = <DateTime, List<EventItem>>{};
    for (final event in events) {
      final month = DateTime(event.startDate.year, event.startDate.month);
      grouped.putIfAbsent(month, () => []).add(event);
    }
    return grouped.entries.toList();
  }

  String _monthLabel(DateTime month) =>
      '${_monthNames[month.month - 1]} ${month.year}';

  String _monthAbbreviation(int month) =>
      _monthNames[month - 1].substring(0, 3).toUpperCase();

  String _dateDetails(DateTime date) =>
      '${_weekdayNames[date.weekday - 1]} • '
      '${date.hour.toString().padLeft(2, '0')}:'
      '${date.minute.toString().padLeft(2, '0')}';

  String _categoryLabel(String category) => switch (category) {
    'PRAZO' => 'Prazo',
    'PROCESSO_SELETIVO' => 'Processo seletivo',
    _ => 'Evento',
  };

  static const _monthNames = [
    'Janeiro',
    'Fevereiro',
    'Março',
    'Abril',
    'Maio',
    'Junho',
    'Julho',
    'Agosto',
    'Setembro',
    'Outubro',
    'Novembro',
    'Dezembro',
  ];

  static const _weekdayNames = [
    'Segunda-feira',
    'Terça-feira',
    'Quarta-feira',
    'Quinta-feira',
    'Sexta-feira',
    'Sábado',
    'Domingo',
  ];
}

class _EventMessage extends StatelessWidget {
  const _EventMessage({required this.icon, required this.message, this.action});

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: const Color(0xFFC52F3D)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}

class _EventFilter extends StatelessWidget {
  const _EventFilter({required this.showUpcoming, required this.onChanged});

  final bool showUpcoming;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF1ECEE),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Expanded(
            child: _FilterButton(
              label: 'Próximos',
              selected: showUpcoming,
              onTap: () => onChanged(true),
            ),
          ),
          Expanded(
            child: _FilterButton(
              label: 'Passados',
              selected: !showUpcoming,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFC52F3D) : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

class _MonthTitle extends StatelessWidget {
  const _MonthTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: Colors.black,
        fontSize: 16,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.day,
    required this.month,
    required this.title,
    required this.subtitle,
    required this.details,
    required this.location,
  });

  final String day;
  final String month;
  final String title;
  final String subtitle;
  final String details;
  final String location;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE9E5E6)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 58,
              child: Center(
                child: Container(
                  width: 50,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF3F3),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFF3DEDF)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        day,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFFC52F3D),
                          fontSize: 25,
                          height: 1,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        month,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Color(0xFF777777),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(
              width: 1,
              height: 76,
              margin: const EdgeInsets.only(right: 12),
              color: const Color(0xFFF0F0F0),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Colors.black,
                      fontSize: 14,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    details,
                    style: const TextStyle(
                      color: Color(0xFF555555),
                      fontSize: 11,
                    ),
                  ),
                  Text(
                    location,
                    style: const TextStyle(
                      color: Color(0xFF555555),
                      fontSize: 11,
                    ),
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
