class SemesterCurriculum {
  const SemesterCurriculum({required this.semester, required this.subjects});

  final int semester;
  final List<CourseSubject> subjects;

  factory SemesterCurriculum.fromJson(Map<String, dynamic> json) {
    return SemesterCurriculum(
      semester: json['semester'] as int,
      subjects: (json['subjects'] as List<dynamic>)
          .map(
            (subject) => CourseSubject.fromJson(
              Map<String, dynamic>.from(subject as Map),
            ),
          )
          .toList(),
    );
  }
}

class CourseSubject {
  const CourseSubject({
    required this.name,
    this.workloadHours,
    this.description,
  });

  final String name;
  final int? workloadHours;
  final String? description;

  factory CourseSubject.fromJson(Map<String, dynamic> json) {
    return CourseSubject(
      name: json['name'] as String,
      workloadHours: json['workloadHours'] as int?,
      description: json['description'] as String?,
    );
  }
}
