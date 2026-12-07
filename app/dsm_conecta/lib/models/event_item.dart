class EventItem {
  const EventItem({
    required this.id,
    required this.title,
    required this.category,
    required this.startDate,
    this.description,
    this.endDate,
    this.location,
    this.externalUrl,
  });

  final String id;
  final String title;
  final String category;
  final DateTime startDate;
  final String? description;
  final DateTime? endDate;
  final String? location;
  final String? externalUrl;

  factory EventItem.fromJson(Map<String, dynamic> json) {
    return EventItem(
      id: json['id'] as String,
      title: json['title'] as String,
      category: json['category'] as String,
      startDate: DateTime.parse(json['startDate'] as String).toLocal(),
      description: json['description'] as String?,
      endDate: json['endDate'] == null
          ? null
          : DateTime.parse(json['endDate'] as String).toLocal(),
      location: json['location'] as String?,
      externalUrl: json['externalUrl'] as String?,
    );
  }
}
