import 'package:dsm_conecta/models/dashboard_metrics.dart';
import 'package:dsm_conecta/services/metrics_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converte resumo da API em métricas de painel', () {
    final metrics = DashboardMetrics.fromJson({
      'window_seconds': 300,
      'active_visitors': 2,
      'presences': 3,
      'presences_by_event': [
        {'event_id': 'open-day', 'count': 3},
      ],
      'content_ranking': [
        {'content': 'matriz_curricular', 'accesses': 4},
      ],
      'quiz_distribution': {'DATA_SCIENCE': 2},
      'analysis': {
        'window_accesses': 4,
        'moving_average': 1,
        'standard_deviation': 0.5,
        'threshold': 2,
        'anomaly_detected': true,
      },
    });

    expect(metrics.activeVisitors, 2);
    expect(metrics.presences, 3);
    expect(metrics.presencesByEvent.first.eventId, 'open-day');
    expect(metrics.contentRanking.first.content, 'matriz_curricular');
    expect(metrics.quizDistribution['DATA_SCIENCE'], 2);
    expect(metrics.analysis.anomalyDetected, isTrue);
  });

  test('MetricsService envia Bearer token e recebe resumo', () async {
    final client = MockClient((request) async {
      expect(request.headers['authorization'], 'Bearer token-teste');
      expect(request.url.queryParameters['window_minutes'], '5');
      return http.Response(
        '''
        {
          "window_seconds":300,
          "active_visitors":1,
          "presences":0,
          "presences_by_event":[],
          "content_ranking":[{"content":"matriz_curricular","accesses":1}],
          "quiz_distribution":{},
          "analysis":{
            "window_accesses":1,
            "moving_average":0,
            "standard_deviation":0,
            "threshold":0,
            "anomaly_detected":true
          }
        }
        ''',
        200,
        headers: {'content-type': 'application/json'},
      );
    });
    final service = MetricsService(
      client: client,
      baseUrl: 'http://api.teste',
    );

    final metrics = await service.getSummary(
      token: 'token-teste',
      windowMinutes: 5,
    );

    expect(metrics.activeVisitors, 1);
    expect(metrics.contentRanking.first.content, 'matriz_curricular');
  });

  test('MetricsService rejeita token inválido', () async {
    final client = MockClient(
      (_) async => http.Response(
        '{"detail":"Token administrativo ausente ou inválido."}',
        401,
      ),
    );
    final service = MetricsService(
      client: client,
      baseUrl: 'http://api.teste',
    );

    await expectLater(
      service.getSummary(token: 'invalido', windowMinutes: 5),
      throwsA(
        isA<MetricsApiException>().having(
          (error) => error.statusCode,
          'statusCode',
          401,
        ),
      ),
    );
  });
}
