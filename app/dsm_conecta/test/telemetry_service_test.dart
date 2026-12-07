import 'dart:convert';

import 'package:dsm_conecta/models/device_sensor_reading.dart';
import 'package:dsm_conecta/services/telemetry_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'publica categorias com tópico e envelope compatíveis com o backend',
    () async {
      final transport = _FakeTelemetryTransport();
      final service = TelemetryService(
        transport: transport,
        sessionId: 'session-test',
      );

      await service.publishInteraction('Painel');
      await service.publishQuizResult('DATA_SCIENCE');
      await service.publishPresence('open-day');

      expect(transport.topics, [
        'dsm/prod/app/interacao/painel',
        'dsm/prod/app/quiz/resultado',
        'dsm/prod/app/presenca/checkin',
      ]);
      expect({
        for (final payload in transport.payloads)
          jsonDecode(payload)['event_id'],
      }, hasLength(3));

      final interaction = jsonDecode(transport.payloads[0]);
      expect(interaction['event_id'], isNotEmpty);
      expect(interaction['session_id'], 'session-test');
      expect(interaction['category'], 'interacao');
      expect(interaction['origin'], 'app');
      expect(interaction['schema_version'], '1.0');
      expect(interaction['timestamp'], endsWith('Z'));
      expect(interaction['payload'], {'tela': 'Painel'});

      expect(jsonDecode(transport.payloads[1])['payload'], {
        'profile': 'DATA_SCIENCE',
      });
      expect(jsonDecode(transport.payloads[2])['payload'], {
        'event_id': 'open-day',
      });
      expect(transport.connectCalls, 3);
    },
  );

  test(
    'telemetria de sensores inclui localização exigida pelo backend',
    () async {
      final transport = _FakeTelemetryTransport();
      final service = TelemetryService(
        transport: transport,
        sessionId: 'session-test',
      );
      final reading = DeviceSensorReading(
        generatedAt: DateTime.utc(2025),
        latitude: 51.5,
        longitude: -0.1,
        accuracyMeters: 8.5,
        lux: 120,
        accelerometerX: 1.2,
      );

      await service.publishSensorReading(reading);
      await service.publishSensorReading(
        DeviceSensorReading(generatedAt: DateTime.utc(2025)),
      );
      await service.publishSensorReading(
        DeviceSensorReading(
          generatedAt: DateTime.utc(2025),
          latitude: 51.5,
          longitude: -0.1,
        ),
      );

      expect(transport.topics, ['dsm/prod/app/sensor/readings']);
      expect(jsonDecode(transport.payloads.single)['payload'], {
        'latitude': 51.5,
        'longitude': -0.1,
        'accuracy': 8.5,
        'lux': 120,
        'accelerometer_x': 1.2,
      });
    },
  );

  test('falha de transporte é exposta ao chamador', () async {
    final service = TelemetryService(
      transport: _FakeTelemetryTransport(failOnConnect: true),
      sessionId: 'session-test',
    );

    await expectLater(
      service.publishInteraction('sensores'),
      throwsA(isA<TelemetryException>()),
    );
  });
}

class _FakeTelemetryTransport implements TelemetryTransport {
  _FakeTelemetryTransport({this.failOnConnect = false});

  final bool failOnConnect;
  final List<String> topics = [];
  final List<String> payloads = [];
  int connectCalls = 0;

  @override
  Future<void> connect() async {
    connectCalls++;
    if (failOnConnect) {
      throw const TelemetryException('broker indisponível');
    }
  }

  @override
  Future<void> publish(String topic, String payload) async {
    topics.add(topic);
    payloads.add(payload);
  }

  @override
  Future<void> close() async {}
}
