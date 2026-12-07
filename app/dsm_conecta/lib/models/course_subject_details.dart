class CourseSubjectDetails {
  const CourseSubjectDetails({
    required this.name,
    required this.description,
    required this.topics,
  });

  final String name;
  final String description;
  final List<String> topics;

  factory CourseSubjectDetails.fromJson(Map<String, dynamic> json) {
    return CourseSubjectDetails(
      name: json['name'] as String,
      description: json['description'] as String,
      topics: (json['topics'] as List<dynamic>).cast<String>(),
    );
  }
}
