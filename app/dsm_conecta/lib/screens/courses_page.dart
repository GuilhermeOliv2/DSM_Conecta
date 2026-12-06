import 'package:material_ui/material_ui.dart';

class CoursesPage extends StatelessWidget {
  const CoursesPage({super.key});

  static const _courses = [
    _Course(
      title: 'Desenvolvimento Web I',
      description:
          'Uma descrição do curso... Far far away, behind the word '
          'mountains, far from the countries Vokalia and Consonantia, '
          'there live the blind texts.',
      classes: 80,
      modality: 'presencial / remoto / híbrido',
      semester: '1º',
    ),
    _Course(
      title: 'Desenvolvimento Web I',
      description:
          'Uma descrição do curso... Far far away, behind the word '
          'mountains, far from the countries Vokalia and Consonantia, '
          'there live the blind texts.',
      classes: 80,
      modality: 'presencial / remoto / híbrido',
      semester: '1º',
    ),
    _Course(
      title: 'Desenvolvimento Web I',
      description:
          'Uma descrição do curso... Far far away, behind the word '
          'mountains, far from the countries Vokalia and Consonantia, '
          'there live the blind texts.',
      classes: 80,
      modality: 'presencial / remoto / híbrido',
      semester: '1º',
    ),
    _Course(
      title: 'Desenvolvimento Web I',
      description:
          'Uma descrição do curso... Far far away, behind the word '
          'mountains, far from the countries Vokalia and Consonantia, '
          'there live the blind texts.',
      classes: 80,
      modality: 'presencial / remoto / híbrido',
      semester: '1º',
    ),
    _Course(
      title: 'Desenvolvimento Web I',
      description:
          'Uma descrição do curso... Far far away, behind the word '
          'mountains, far from the countries Vokalia and Consonantia, '
          'there live the blind texts.',
      classes: 80,
      modality: 'presencial / remoto / híbrido',
      semester: '1º',
    ),
  ];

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
            tooltip: 'Configurações',
            onPressed: () {},
            icon: const Icon(Icons.settings_outlined, color: Color(0xFF555555)),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: ListView(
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
                for (final course in _courses) _CourseCard(course: course),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Course {
  const _Course({
    required this.title,
    required this.description,
    required this.classes,
    required this.modality,
    required this.semester,
  });

  final String title;
  final String description;
  final int classes;
  final String modality;
  final String semester;
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course});

  final _Course course;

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
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _CourseArtwork(),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        course.title,
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 12,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        course.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFF333333),
                          fontSize: 9,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  color: Color(0xFFC52F3D),
                  size: 13,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Quantidade de aulas: ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: '${course.classes} aulas'),
                      ],
                    ),
                    style: const TextStyle(fontSize: 9, color: Colors.black),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                const Icon(Icons.bar_chart, color: Color(0xFFC52F3D), size: 13),
                const SizedBox(width: 4),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(
                          text: 'Modalidade: ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: course.modality),
                      ],
                    ),
                    style: const TextStyle(fontSize: 9, color: Colors.black),
                  ),
                ),
                const SizedBox(width: 8),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(
                        text: 'semestre: ',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: course.semester),
                    ],
                  ),
                  style: const TextStyle(fontSize: 9, color: Colors.black),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CourseArtwork extends StatelessWidget {
  const _CourseArtwork();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 42,
      decoration: BoxDecoration(
        color: const Color(0xFF700B13),
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF7F0D17), Color(0xFF5C0710)],
        ),
      ),
    );
  }
}
