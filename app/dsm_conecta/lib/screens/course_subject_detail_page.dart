import 'package:material_ui/material_ui.dart';

import '../models/course_subject_details.dart';
import '../models/course_curriculum.dart';
import '../services/course_subject_details_service.dart';

class CourseSubjectDetailPage extends StatefulWidget {
  const CourseSubjectDetailPage({
    super.key,
    required this.subject,
    required this.semester,
    this.detailsService,
  });

  final CourseSubject subject;
  final int semester;
  final CourseSubjectDetailsService? detailsService;

  @override
  State<CourseSubjectDetailPage> createState() =>
      _CourseSubjectDetailPageState();
}

class _CourseSubjectDetailPageState extends State<CourseSubjectDetailPage> {
  late final CourseSubjectDetailsService _service;
  late Future<CourseSubjectDetails> _details;

  @override
  void initState() {
    super.initState();
    _service = widget.detailsService ?? CourseSubjectDetailsService();
    _details = _service.getDetails(widget.subject.name);
  }

  void _retry() {
    setState(() => _details = _service.getDetails(widget.subject.name));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9EEEE),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text('Sobre a disciplina'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: FutureBuilder<CourseSubjectDetails>(
              future: _details,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return _DetailsMessage(
                    message: snapshot.error.toString(),
                    action: TextButton.icon(
                      onPressed: _retry,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Tentar novamente'),
                    ),
                  );
                }
                final details = snapshot.data!;
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF7F0D17), Color(0xFF4F0710)],
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.menu_book_rounded,
                            color: Colors.white,
                            size: 38,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              details.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                height: 1.2,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _InfoChip(label: '${widget.semester}º semestre'),
                        if (widget.subject.workloadHours != null)
                          _InfoChip(
                            label: '${widget.subject.workloadHours} horas',
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    const _SectionTitle('Sobre a matéria'),
                    const SizedBox(height: 8),
                    Text(
                      details.description,
                      style: const TextStyle(
                        color: Color(0xFF333333),
                        fontSize: 15,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 22),
                    const _SectionTitle('O que você vai aprender'),
                    const SizedBox(height: 8),
                    Card(
                      color: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: Color(0xFFE7DADB)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final topic in details.topics)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(
                                      Icons.check_circle_outline,
                                      color: Color(0xFF700B13),
                                      size: 19,
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        topic,
                                        style: const TextStyle(
                                          height: 1.4,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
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

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      backgroundColor: Colors.white,
      side: const BorderSide(color: Color(0xFFE7DADB)),
      label: Text(label),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        color: Color(0xFF700B13),
        fontSize: 17,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _DetailsMessage extends StatelessWidget {
  const _DetailsMessage({required this.message, this.action});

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
            const Icon(Icons.info_outline, size: 42, color: Color(0xFF700B13)),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            ?action,
          ],
        ),
      ),
    );
  }
}
