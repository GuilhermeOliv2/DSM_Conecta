import 'package:material_ui/material_ui.dart';

import '../models/course_curriculum.dart';
import 'course_subject_detail_page.dart';
import '../services/catalog_service.dart';

class CoursesPage extends StatefulWidget {
  const CoursesPage({super.key, this.service});

  final CatalogService? service;

  @override
  State<CoursesPage> createState() => _CoursesPageState();
}

class _CoursesPageState extends State<CoursesPage> {
  late final CatalogService _service;
  late final bool _ownsService;
  late Future<List<SemesterCurriculum>> _curriculum;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? CatalogService();
    _curriculum = _service.getCurriculum();
  }

  @override
  void dispose() {
    if (_ownsService) _service.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() => _curriculum = _service.getCurriculum());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9EEEE),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leadingWidth: 150,
        leading: Row(
          children: [
            IconButton(
              tooltip: 'Abrir menu',
              onPressed: () {},
              icon: const Icon(Icons.menu, color: Color(0xFF333333)),
            ),
            const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DSM',
                  style: TextStyle(
                    color: Color(0xFFC52F3D),
                    fontSize: 13,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                Text(
                  'Conecta',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 11,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar disciplinas',
            onPressed: _reload,
            icon: const Icon(Icons.refresh, color: Color(0xFF555555)),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: FutureBuilder<List<SemesterCurriculum>>(
              future: _curriculum,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _CatalogError(
                    message: snapshot.error.toString(),
                    onRetry: _reload,
                  );
                }
                final semesters = snapshot.data ?? const [];
                if (semesters.isEmpty) {
                  return const _CatalogMessage(
                    icon: Icons.menu_book_outlined,
                    message: 'A matriz curricular ainda não está disponível.',
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 24),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 14),
                      child: Text(
                        'Disciplinas DSM',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.black,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          decoration: TextDecoration.underline,
                          decorationColor: Color(0xFFC52F3D),
                        ),
                      ),
                    ),
                    for (final semester in semesters) ...[
                      _SemesterHeading(semester: semester.semester),
                      for (final subject in semester.subjects)
                        _CourseCard(
                          subject: subject,
                          semester: semester.semester,
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CourseSubjectDetailPage(
                                  subject: subject,
                                  semester: semester.semester,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _SemesterHeading extends StatelessWidget {
  const _SemesterHeading({required this.semester});

  final int semester;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 8, 2, 8),
      child: Text(
        '$semesterº Semestre',
        style: const TextStyle(
          color: Color(0xFF700B13),
          fontSize: 15,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.subject,
    required this.semester,
    required this.onTap,
  });

  final CourseSubject subject;
  final int semester;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: const Color(0xFFFFFEFE),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: const BorderSide(color: Color(0xFFD8CFD0)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Padding(
          padding: const EdgeInsets.all(7),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CourseArtwork(
                    icon: _iconForSubject(subject.name),
                    label: subject.name,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        subject.name,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 13,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFF700B13)),
                ],
              ),
              if (subject.description != null ||
                  subject.workloadHours != null) ...[
                const SizedBox(height: 7),
                if (subject.description != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      subject.description!,
                      style: const TextStyle(
                        color: Color(0xFF555555),
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (subject.workloadHours != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${subject.workloadHours} horas • $semesterº semestre',
                      style: const TextStyle(
                        color: Color(0xFF555555),
                        fontSize: 10,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

IconData _iconForSubject(String name) {
  final normalized = name.toLowerCase();
  if (normalized.contains('inglês')) return Icons.translate;
  if (normalized.contains('banco de dados') ||
      normalized.contains('modelagem de banco')) {
    return Icons.storage;
  }
  if (normalized.contains('web')) return Icons.code;
  if (normalized.contains('design') || normalized.contains('(ux)')) {
    return Icons.design_services;
  }
  if (normalized.contains('algoritmos') || normalized.contains('estrutura')) {
    return Icons.account_tree;
  }
  if (normalized.contains('matemática') || normalized.contains('álgebra')) {
    return Icons.functions;
  }
  if (normalized.contains('estatística')) return Icons.bar_chart;
  if (normalized.contains('nuvem')) return Icons.cloud;
  if (normalized.contains('móveis')) return Icons.phone_android;
  if (normalized.contains('segurança')) return Icons.security;
  if (normalized.contains('internet das coisas')) return Icons.sensors;
  if (normalized.contains('linguagem natural')) return Icons.record_voice_over;
  if (normalized.contains('mineração')) return Icons.query_stats;
  if (normalized.contains('qualidade') || normalized.contains('testes')) {
    return Icons.verified;
  }
  if (normalized.contains('gestão ágil')) return Icons.view_kanban;
  if (normalized.contains('redação')) return Icons.description;
  if (normalized.contains('ética')) return Icons.gavel;
  if (normalized.contains('interação humano')) return Icons.touch_app;
  if (normalized.contains('redes')) return Icons.router;
  if (normalized.contains('contínua')) return Icons.all_inclusive;
  if (normalized.contains('aprendizagem de máquina')) return Icons.psychology;
  if (normalized.contains('engenharia de software')) return Icons.build;
  if (normalized.contains('multiplataforma')) return Icons.devices;
  return Icons.terminal;
}

class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return _CatalogMessage(
      icon: Icons.cloud_off_outlined,
      message: 'Não foi possível carregar as disciplinas: $message',
      action: TextButton.icon(
        onPressed: onRetry,
        icon: const Icon(Icons.refresh),
        label: const Text('Tentar novamente'),
      ),
    );
  }
}

class _CatalogMessage extends StatelessWidget {
  const _CatalogMessage({
    required this.icon,
    required this.message,
    this.action,
  });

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
            Icon(icon, size: 40, color: const Color(0xFF700B13)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}

class _CourseArtwork extends StatelessWidget {
  const _CourseArtwork({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFF700B13),
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7F0D17), Color(0xFF5C0710)],
        ),
      ),
      child: Semantics(
        label: 'Ícone da matéria: $label',
        child: Icon(icon, color: Colors.white, size: 25),
      ),
    );
  }
}
