import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'models/device_sensor_reading.dart';
import 'screens/admin_login_dialog.dart';
import 'screens/analytics_dashboard_page.dart';
import 'screens/sensor_consent_page.dart';
import 'services/dsm_api_client.dart';
import 'screens/home/home_shell.dart';
import 'screens/sensor_consent_page.dart';
import 'services/conteudo_service.dart';
import 'services/device_sensor_service.dart';
import 'theme/tema.dart';

void main() {
  runApp(const DsmConectaApp());
}

class DsmConectaApp extends StatefulWidget {
  const DsmConectaApp({super.key, this.onConsentChanged, this.apiClient});

  final Future<void> Function(bool)? onConsentChanged;
  final DsmApiClient? apiClient;

  @override
  State<DsmConectaApp> createState() => _DsmConectaAppState();
}

class _DsmConectaAppState extends State<DsmConectaApp> {
  late final DeviceSensorService _sensorService;
  late final DsmApiClient _apiClient;
  DeviceSensorReading? _latestReading;
  String? _sensorError;
  String? _telemetryError;
  Future<AppSession>? _sessionFuture;
  AppSession? _appSession;
  DateTime? _lastSensorUpload;
  late final ConteudoService _conteudoService;
  final _latestReading = ValueNotifier<DeviceSensorReading?>(null);
  final _sensorError = ValueNotifier<String?>(null);
  bool _consentGiven = false;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? DsmApiClient();
    _sensorService = DeviceSensorService(onReading: _handleSensorReading);
    _conteudoService = widget.conteudoService ?? ConteudoService();
    _sensorService = DeviceSensorService(
      onReading: (reading) {
        if (mounted) _latestReading.value = reading;
      },
    );
  }

  @override
  void dispose() {
    _sensorService.stop();
    final endingSession = _endAppSession();
    if (widget.apiClient == null) {
      unawaited(endingSession.whenComplete(_apiClient.close));
    } else {
      unawaited(endingSession);
    }
    super.dispose();
  }

  Future<void> _openAdminDashboard(BuildContext context) async {
    final accessToken = await showDialog<String>(
      context: context,
      builder: (_) => AdminLoginDialog(apiClient: _apiClient),
    );
    if (!context.mounted || accessToken == null) return;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalyticsDashboardPage(
          apiClient: _apiClient,
          accessToken: accessToken,
        ),
      ),
    );
  }

  Future<void> _handleConsentChanged(bool consentGiven) async {
    if (!consentGiven) {
      await _sensorService.stop();
      try {
        await _endAppSession(revokeConsent: true);
        if (mounted) {
          setState(() {
            _sensorError = null;
            _telemetryError = null;
          });
        }
      } on Exception catch (error) {
        if (mounted) setState(() => _telemetryError = error.toString());
        throw SensorAccessException(
          'Sensores parados localmente, mas não foi possível registrar '
          'a revogação no servidor: $error',
        );
      }
      _sensorError.value = null;
      return;
    }

    try {
      final session = await _ensureAppSession();
      await _apiClient.recordSensorConsent(
        sessionToken: session.sessionToken,
        granted: true,
      );
      await _sensorService.start();
      if (mounted) {
        setState(() {
          _sensorError = null;
          _telemetryError = null;
        });
      }
    } on SensorAccessException catch (error) {
      await _sensorService.stop();
      await _endAppSession(revokeConsent: true);
      if (mounted) setState(() => _sensorError = error.toString());
      if (mounted) _sensorError.value = null;
    } on SensorAccessException catch (error) {
      await _sensorService.stop();
      if (mounted) _sensorError.value = error.toString();
      rethrow;
    } on Exception catch (error) {
      await _sensorService.stop();
      await _endAppSession(revokeConsent: true);
      if (mounted) setState(() => _telemetryError = error.toString());
      throw SensorAccessException(
        'Não foi possível registrar a sessão ou o consentimento na API: $error',
      );
    }
  }

  Future<AppSession> _ensureAppSession() async {
    final pending = _sessionFuture;
    if (pending != null) return pending;

    final future = _apiClient.startAppSession(platform: _platformName());
    _sessionFuture = future;
    try {
      final session = await future;
      _appSession = session;
      return session;
    } on Exception {
      _sessionFuture = null;
      rethrow;
    }
  }

  Future<void> _endAppSession({bool revokeConsent = false}) async {
    var session = _appSession;
    if (session == null && _sessionFuture != null) {
      try {
        session = await _sessionFuture;
      } on Exception {
        _sessionFuture = null;
        return;
      }
    }
    if (session == null) return;

    try {
      if (revokeConsent) {
        await _apiClient.recordSensorConsent(
          sessionToken: session.sessionToken,
          granted: false,
        );
      }
    } finally {
      try {
        await _apiClient.endAppSession(sessionToken: session.sessionToken);
      } finally {
        _appSession = null;
        _sessionFuture = null;
        _lastSensorUpload = null;
      }
    }
  }

  void _handleSensorReading(DeviceSensorReading reading) {
    if (!mounted) return;
    setState(() => _latestReading = reading);

    final session = _appSession;
    final now = DateTime.now();
    final lastUpload = _lastSensorUpload;
    if (session == null ||
        reading.latitude == null ||
        reading.longitude == null ||
        reading.accuracyMeters == null ||
        (lastUpload != null &&
            now.difference(lastUpload) < const Duration(minutes: 1))) {
      return;
    }

    _lastSensorUpload = now;
    unawaited(_uploadSensorReading(session, reading));
  }

  Future<void> _uploadSensorReading(
    AppSession session,
    DeviceSensorReading reading,
  ) async {
    try {
      await _apiClient.sendSensorReading(
        sessionId: session.sessionId,
        sessionToken: session.sessionToken,
        occurredAt: reading.generatedAt,
        latitude: reading.latitude!,
        longitude: reading.longitude!,
        accuracyMeters: reading.accuracyMeters!,
        eventIdMicros: reading.generatedAt.microsecondsSinceEpoch,
        lux: reading.lux,
        accelerometerX: reading.accelerometerX,
        accelerometerY: reading.accelerometerY,
        accelerometerZ: reading.accelerometerZ,
      );
      if (mounted) setState(() => _telemetryError = null);
    } on Exception catch (error) {
      if (mounted) setState(() => _telemetryError = error.toString());
    }
  }

  String _platformName() {
    if (kIsWeb) return 'Web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      TargetPlatform.windows => 'Windows',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.linux => 'Linux',
      TargetPlatform.fuchsia => 'Fuchsia',
    };
  }

  Future<void> _changeConsent(bool consentGiven) async {
    try {
      await (widget.onConsentChanged ?? _handleConsentChanged)(consentGiven);
      _consentGiven = consentGiven;
    } on SensorAccessException {
      _consentGiven = false;
      rethrow;
    }
  }

  void _openPrivacy(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: Listenable.merge([_latestReading, _sensorError]),
          builder: (_, _) => SensorConsentPage(
            initialConsent: _consentGiven,
            onConsentChanged: _changeConsent,
            latestReading: _latestReading.value,
            sensorError: _sensorError.value,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DSM Conecta',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: Builder(
        builder: (context) => SensorConsentPage(
          onConsentChanged: widget.onConsentChanged ?? _handleConsentChanged,
          latestReading: _latestReading,
          sensorError: _sensorError,
          telemetryError: _telemetryError,
          onOpenDashboard: () => _openAdminDashboard(context),
        ),
      ),
    );
  }
}
