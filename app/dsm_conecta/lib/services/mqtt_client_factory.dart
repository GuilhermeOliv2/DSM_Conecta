import 'package:mqtt_client/mqtt_client.dart';

import 'mqtt_client_factory_native.dart'
    if (dart.library.js_interop) 'mqtt_client_factory_web.dart'
    as implementation;

MqttClient createMqttClient(String host, int port, String clientId) =>
    implementation.createMqttClient(host, port, clientId);
