import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'models/device_sensor_reading.dart';
import 'screens/admin_login_dialog.dart';
import 'screens/analytics_dashboard_page.dart';
import 'screens/home/home_shell.dart';
import 'screens/sensor_consent_page.dart';
import 'services/catalog_service.dart';
import 'services/conteudo_service.dart';
import 'services/device_sensor_service.dart';
import 'services/dsm_api_client.dart';
import 'services/telemetry_service.dart';
import 'theme/tema.dart';

void main() {
  runApp(const DsmConectaApp());
}

class DsmConectaApp extends StatefulWidget {
  const DsmConectaApp({
    super.key,
    this.onConsentChanged,
    this.apiClient,
    this.telemetryService,
    this.catalogService,
    this.conteudoService,
  });

  final Future<void> Function(bool)? onConsentChanged;
  final DsmApiClient? apiClient;
  final TelemetryService? telemetryService;
  final CatalogService? catalogService;
  final ConteudoService? conteudoService;

  @override
  State<DsmConectaApp> createState() => _DsmConectaAppState();
}

class _DsmConectaAppState extends State<DsmConectaApp> {
  late final DeviceSensorService _sensorService;
  late final DsmApiClient _apiClient;
  late final TelemetryService _telemetryService;
  late final CatalogService _catalogService;
  late final ConteudoService _conteudoService;
  final _latestReading = ValueNotifier<DeviceSensorReading?>(null);
  final _sensorError = ValueNotifier<String?>(null);
  final _telemetryError = ValueNotifier<String?>(null);
  final _consentGiven = ValueNotifier<bool>(false);
  Future<AppSession>? _sessionFuture;
  AppSession? _appSession;
  DateTime? _lastSensorUpload;
  DateTime? _lastSensorEventAt;

  @override
  void initState() {
    super.initState();
    _apiClient = widget.apiClient ?? DsmApiClient();
    _telemetryService = widget.telemetryService ?? TelemetryService();
    _catalogService = widget.catalogService ?? CatalogService();
    _conteudoService = widget.conteudoService ?? ConteudoService();
    _sensorService = DeviceSensorService(onReading: _handleSensorReading);
  }

  @override
  void dispose() {
    unawaited(_sensorService.stop());
    unawaited(_telemetryService.dispose());
    _catalogService.dispose();
    _conteudoService.dispose();
    final endingSession = _endAppSession();
    if (widget.apiClient == null) {
      unawaited(endingSession.whenComplete(_apiClient.close));
    } else {
      unawaited(endingSession);
    }
    _latestReading.dispose();
    _sensorError.dispose();
    _telemetryError.dispose();
    _consentGiven.dispose();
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
          onOpenSensors: () => _openPrivacy(context),
        ),
      ),
    );
  }

  Future<void> _handleConsentChanged(bool consentGiven) async {
    if (!consentGiven) {
      await _sensorService.stop();
      try {
        await _endAppSession(revokeConsent: true);
        _consentGiven.value = false;
        _sensorError.value = null;
        _telemetryError.value = null;
      } on Exception catch (error) {
        _telemetryError.value = error.toString();
        throw SensorAccessException(
          'Sensores parados localmente, mas não foi possível registrar '
          'a revogação no servidor: $error',
        );
      }
      return;
    }

    try {
      final session = await _ensureAppSession();
      await _apiClient.recordSensorConsent(
        sessionToken: session.sessionToken,
        granted: true,
      );
      await _sensorService.start();
      _consentGiven.value = true;
      _sensorError.value = null;
      _telemetryError.value = null;
    } on SensorAccessException catch (error) {
      await _sensorService.stop();
      await _endAppSession(revokeConsent: true);
      _sensorError.value = error.toString();
      rethrow;
    } on Exception catch (error) {
      await _sensorService.stop();
      await _endAppSession(revokeConsent: true);
      _telemetryError.value = error.toString();
      throw SensorAccessException(
        'Não foi possível registrar a sessão ou o consentimento na API: $error',
      );
    }
  }

  Future<void> _changeConsent(bool consentGiven) async {
    if (!consentGiven) {
      _consentGiven.value = false;
      _lastSensorEventAt = null;
    }

    try {
      await (widget.onConsentChanged ?? _handleConsentChanged)(consentGiven);
      _consentGiven.value = consentGiven;
    } on SensorAccessException {
      _consentGiven.value = false;
      rethrow;
    }
  }

  Future<void> _publishSensorReading(DeviceSensorReading reading) async {
    if (!_consentGiven.value) return;
    final now = DateTime.now();
    final lastSent = _lastSensorEventAt;
    if (lastSent != null && now.difference(lastSent).inSeconds < 10) return;
    _lastSensorEventAt = now;
    await _publish(() => _telemetryService.publishSensorReading(reading));
  }

  Future<void> _publishNavigation(String screen) =>
      _publish(() => _telemetryService.publishInteraction(screen));

  Future<void> _publish(Future<void> Function() publish) async {
    try {
      await publish();
      if (mounted) _telemetryError.value = null;
    } on TelemetryException catch (error) {
      if (mounted) _telemetryError.value = error.toString();
    }
  }

  void _openPrivacy(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ListenableBuilder(
          listenable: Listenable.merge([
            _latestReading,
            _sensorError,
            _telemetryError,
            _consentGiven,
          ]),
          builder: (_, _) => SensorConsentPage(
            initialConsent: _consentGiven.value,
            onConsentChanged: _changeConsent,
            latestReading: _latestReading.value,
            sensorError: _sensorError.value,
            telemetryError: _telemetryError.value,
            onOpenDashboard: () => _openAdminDashboard(context),
          ),
        ),
      ),
    );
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
    _latestReading.value = reading;
    unawaited(_publishSensorReading(reading));

    final session = _appSession;
    final now = DateTime.now();
    final lastUpload = _lastSensorUpload;
    if (!_consentGiven.value ||
        session == null ||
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
      if (mounted) _telemetryError.value = null;
    } on Exception catch (error) {
      if (mounted) _telemetryError.value = error.toString();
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

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DSM Conecta',
      theme: temaDsm(),
      home: HomeShell(
        servico: _conteudoService,
        catalogService: _catalogService,
        onAbrirPrivacidade: _openPrivacy,
        onNavigation: _publishNavigation,
        onAbrirPainel: _openAdminDashboard,
      ),
    );
  }
}
