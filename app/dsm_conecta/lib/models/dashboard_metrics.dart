class DashboardMetrics {
  const DashboardMetrics({
    required this.windowSeconds,
    required this.activeVisitors,
    required this.presences,
    required this.presencesByEvent,
    required this.contentRanking,
    required this.quizDistribution,
    required this.analysis,
  });

  final int windowSeconds;
  final int activeVisitors;
  final int presences;
  final List<EventPresence> presencesByEvent;
  final List<ContentAccess> contentRanking;
  final Map<String, int> quizDistribution;
  final AccessAnalysis analysis;

  factory DashboardMetrics.fromJson(Map<String, dynamic> json) {
    return DashboardMetrics(
      windowSeconds: json['window_seconds'] as int,
      activeVisitors: json['active_visitors'] as int,
      presences: json['presences'] as int,
      presencesByEvent: ((json['presences_by_event'] as List<dynamic>? ?? [])
              .map(
                (item) => EventPresence.fromJson(
                  Map<String, dynamic>.from(item as Map),
                ),
              )
              .toList()),
      contentRanking: ((json['content_ranking'] as List<dynamic>? ?? [])
          .map(
            (item) => ContentAccess.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList()),
      quizDistribution: Map<String, int>.from(
        json['quiz_distribution'] as Map? ?? const {},
      ),
      analysis: AccessAnalysis.fromJson(
        Map<String, dynamic>.from(json['analysis'] as Map),
      ),
    );
  }
}

class EventPresence {
  const EventPresence({required this.eventId, required this.count});

  final String eventId;
  final int count;

  factory EventPresence.fromJson(Map<String, dynamic> json) {
    return EventPresence(
      eventId: json['event_id'] as String,
      count: json['count'] as int,
    );
  }
}

class ContentAccess {
  const ContentAccess({required this.content, required this.accesses});

  final String content;
  final int accesses;

  factory ContentAccess.fromJson(Map<String, dynamic> json) {
    return ContentAccess(
      content: json['content'] as String,
      accesses: json['accesses'] as int,
    );
  }
}

class AccessAnalysis {
  const AccessAnalysis({
    required this.windowAccesses,
    required this.movingAverage,
    required this.standardDeviation,
    required this.threshold,
    required this.anomalyDetected,
  });

  final int windowAccesses;
  final double movingAverage;
  final double standardDeviation;
  final double threshold;
  final bool anomalyDetected;

  factory AccessAnalysis.fromJson(Map<String, dynamic> json) {
    return AccessAnalysis(
      windowAccesses: json['window_accesses'] as int,
      movingAverage: (json['moving_average'] as num).toDouble(),
      standardDeviation: (json['standard_deviation'] as num).toDouble(),
      threshold: (json['threshold'] as num).toDouble(),
      anomalyDetected: json['anomaly_detected'] as bool,
    );
  }
}
