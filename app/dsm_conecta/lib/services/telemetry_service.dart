import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';

import '../models/device_sensor_reading.dart';
import 'mqtt_client_factory.dart';

const _mqttHost = String.fromEnvironment(
  'MQTT_HOST',
  defaultValue: '127.0.0.1',
);
const _mqttPort = int.fromEnvironment('MQTT_PORT', defaultValue: 0);
const _mqttUser = String.fromEnvironment('MQTT_USER');
const _mqttPassword = String.fromEnvironment('MQTT_PASSWORD');

class TelemetryException implements Exception {
  const TelemetryException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class TelemetryTransport {
  Future<void> connect();
  Future<void> publish(String topic, String payload);
  Future<void> close();
}

class TelemetryService {
  TelemetryService({TelemetryTransport? transport, String? sessionId})
    : _transport = transport ?? MqttTelemetryTransport(),
      sessionId = sessionId ?? 'session-${_randomHex(24)}';

  final TelemetryTransport _transport;
  final String sessionId;

  Future<void> publishInteraction(String screen) {
    final value = _requireValue(screen, 'Tela');
    return _publish('interacao', _topicIdentifier(value), {'tela': value});
  }

  Future<void> publishQuizResult(String profile) => _publish(
    'quiz',
    'resultado',
    {'profile': _requireValue(profile, 'Perfil')},
  );

  Future<void> publishPresence(String eventId) => _publish(
    'presenca',
    'checkin',
    {'event_id': _requireValue(eventId, 'Evento')},
  );

  Future<void> publishSensorReading(DeviceSensorReading reading) {
    final latitude = reading.latitude;
    final longitude = reading.longitude;
    final accuracy = reading.accuracyMeters;
    if (latitude == null || longitude == null || accuracy == null) {
      return Future<void>.value();
    }

    final payload = <String, Object>{
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
    };
    if (reading.lux != null) payload['lux'] = reading.lux!;
    if (reading.accelerometerX != null) {
      payload['accelerometer_x'] = reading.accelerometerX!;
    }
    if (reading.accelerometerY != null) {
      payload['accelerometer_y'] = reading.accelerometerY!;
    }
    if (reading.accelerometerZ != null) {
      payload['accelerometer_z'] = reading.accelerometerZ!;
    }
    if (payload.isEmpty) return Future<void>.value();
    return _publish('sensor', 'readings', payload);
  }

  Future<void> dispose() => _transport.close();

  Future<void> _publish(
    String category,
    String identifier,
    Map<String, Object> payload,
  ) async {
    final now = DateTime.now().toUtc();
    final event = {
      'event_id': '${now.microsecondsSinceEpoch}-${_randomHex(16)}',
      'session_id': sessionId,
      'category': category,
      'origin': 'app',
      'timestamp': now.toIso8601String(),
      'schema_version': '1.0',
      'payload': payload,
    };

    try {
      await _transport.connect();
      await _transport.publish(
        'dsm/prod/app/$category/$identifier',
        jsonEncode(event),
      );
    } on TelemetryException {
      rethrow;
    } catch (error) {
      throw TelemetryException('Falha ao publicar telemetria: $error');
    }
  }
}

class MqttTelemetryTransport implements TelemetryTransport {
  MqttClient? _client;

  @override
  Future<void> connect() async {
    final port = _mqttPort == 0 ? (kIsWeb ? 9001 : 1883) : _mqttPort;
    if (_mqttHost.trim().isEmpty || port < 1 || port > 65535) {
      throw const TelemetryException('Configuração do broker MQTT inválida.');
    }
    if (_mqttUser.isEmpty || _mqttPassword.isEmpty) {
      throw const TelemetryException(
        'Defina MQTT_USER e MQTT_PASSWORD para conectar ao broker.',
      );
    }

    final currentClient = _client;
    if (currentClient?.connectionStatus?.state ==
        MqttConnectionState.connected) {
      return;
    }

    final client = createMqttClient(
      _mqttHost,
      port,
      'dsm-app-${_randomHex(20)}',
    );
    client.logging(on: false);
    client.keepAlivePeriod = 30;
    client.autoReconnect = true;
    _client = client;

    try {
      await client.connect(_mqttUser, _mqttPassword);
    } catch (error) {
      client.disconnect();
      _client = null;
      throw TelemetryException('Falha ao conectar ao broker MQTT: $error');
    }

    if (client.connectionStatus?.state != MqttConnectionState.connected) {
      final status = client.connectionStatus?.returnCode;
      client.disconnect();
      _client = null;
      throw TelemetryException(
        'Broker MQTT recusou a conexão (${status ?? 'sem código'}).',
      );
    }
  }

  @override
  Future<void> publish(String topic, String payload) async {
    final client = _client;
    if (client == null ||
        client.connectionStatus?.state != MqttConnectionState.connected) {
      throw const TelemetryException('Cliente MQTT não está conectado.');
    }

    final published = client.published;
    if (published == null) {
      throw const TelemetryException(
        'Confirmação de publicação MQTT indisponível.',
      );
    }

    final confirmation = Completer<void>();
    int? packetId;
    final subscription = published.listen((message) {
      if (packetId != null &&
          message.variableHeader?.messageIdentifier == packetId &&
          !confirmation.isCompleted) {
        confirmation.complete();
      }
    });

    try {
      final builder = MqttClientPayloadBuilder()..addString(payload);
      packetId = client.publishMessage(
        topic,
        MqttQos.atLeastOnce,
        builder.payload!,
      );
      await confirmation.future.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      throw const TelemetryException(
        'O broker MQTT não confirmou a publicação em 5 segundos.',
      );
    } finally {
      await subscription.cancel();
    }
  }

  @override
  Future<void> close() async {
    _client?.disconnect();
    _client = null;
  }
}

String _requireValue(String value, String label) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    throw TelemetryException('$label não pode ficar vazio.');
  }
  return normalized;
}

String _topicIdentifier(String value) {
  final identifier = value.trim().toLowerCase().replaceAll(
    RegExp(r'[^a-z0-9_-]'),
    '_',
  );
  if (identifier.isEmpty) {
    throw const TelemetryException('Identificador de tópico vazio.');
  }
  return identifier;
}

String _randomHex(int length) {
  final random = Random.secure();
  return List<String>.generate(
    length,
    (_) => random.nextInt(16).toRadixString(16),
  ).join();
}
