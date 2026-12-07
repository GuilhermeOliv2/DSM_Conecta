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
    this.telemetryService,
    this.catalogService,
    this.conteudoService,
    this.apiClient,
  });

  final Future<void> Function(bool)? onConsentChanged;
  final TelemetryService? telemetryService;
  final CatalogService? catalogService;
  final ConteudoService? conteudoService;
  final DsmApiClient? apiClient;

  @override
  State<DsmConectaApp> createState() => _DsmConectaAppState();
}

class _DsmConectaAppState extends State<DsmConectaApp> {
  late final DeviceSensorService _sensorService;
  late final TelemetryService _telemetryService;
  late final CatalogService _catalogService;
  late final ConteudoService _conteudoService;
  late final DsmApiClient _apiClient;
  final _latestReading = ValueNotifier<DeviceSensorReading?>(null);
  final _sensorError = ValueNotifier<String?>(null);
  final _telemetryError = ValueNotifier<String?>(null);
  final _consentGiven = ValueNotifier<bool>(false);
  DateTime? _lastSensorEventAt;
  String? _adminToken;
  AppSession? _appSession;

  @override
  void initState() {
    super.initState();
    _telemetryService = widget.telemetryService ?? TelemetryService();
    _catalogService = widget.catalogService ?? CatalogService();
    _conteudoService = widget.conteudoService ?? ConteudoService();
    _apiClient = widget.apiClient ?? DsmApiClient();
    _sensorService = DeviceSensorService(onReading: _handleSensorReading);
  }

  @override
  void dispose() {
    unawaited(_sensorService.stop());
    unawaited(_telemetryService.dispose());
    _catalogService.dispose();
    _conteudoService.dispose();
    _apiClient.close();
    _latestReading.dispose();
    _sensorError.dispose();
    _telemetryError.dispose();
    _consentGiven.dispose();
    super.dispose();
  }

  Future<void> _handleConsentChanged(bool consentGiven) async {
    if (!consentGiven) {
      await _sensorService.stop();
      _consentGiven.value = false;
      _sensorError.value = null;
      _telemetryError.value = null;
      return;
    }

    try {
      await _sensorService.start();
      _consentGiven.value = true;
      _sensorError.value = null;
      _telemetryError.value = null;
    } on SensorAccessException catch (error) {
      await _sensorService.stop();
      _sensorError.value = error.toString();
      rethrow;
    } on Exception catch (error) {
      await _sensorService.stop();
      _sensorError.value = error.toString();
      throw SensorAccessException(
        'Não foi possível iniciar os sensores: $error',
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
    await _registerSession(consentGiven);
  }

  Future<void> _registerSession(bool consentGiven) async {
    try {
      if (consentGiven) {
        final session =
            _appSession ??
            await _apiClient.startAppSession(platform: _platformName());
        _appSession = session;
        await _apiClient.recordSensorConsent(
          sessionToken: session.sessionToken,
          granted: true,
        );
        return;
      }
      final session = _appSession;
      if (session == null) return;
      _appSession = null;
      await _apiClient.recordSensorConsent(
        sessionToken: session.sessionToken,
        granted: false,
      );
      await _apiClient.endAppSession(sessionToken: session.sessionToken);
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

  Future<void> _publishSensorReading(DeviceSensorReading reading) async {
    if (!_consentGiven.value ||
        reading.latitude == null ||
        reading.longitude == null ||
        reading.accuracyMeters == null) {
      return;
    }
    final now = DateTime.now();
    final lastSent = _lastSensorEventAt;
    if (lastSent != null && now.difference(lastSent).inSeconds < 10) return;
    _lastSensorEventAt = now;
    await _publish(() => _telemetryService.publishSensorReading(reading));
  }

  Future<void> _publishNavigation(String screen) async {
    if (!_consentGiven.value) return;
    await _publish(() => _telemetryService.publishInteraction(screen));
  }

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
          ),
        ),
      ),
    );
  }

  Future<void> _openAdminDashboard(
    BuildContext context,
    void Function(int aba) irPara,
  ) async {
    final accessToken =
        _adminToken ??
        await showDialog<String>(
          context: context,
          builder: (_) => AdminLoginDialog(apiClient: _apiClient),
        );
    if (!context.mounted || accessToken == null) return;
    _adminToken = accessToken;

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalyticsDashboardPage(
          apiClient: _apiClient,
          accessToken: accessToken,
          onOpenSensors: () => _openPrivacy(context),
          onOpenCourses: () => irPara(1),
          onOpenEvents: () => irPara(2),
        ),
      ),
    );
  }

  void _handleSensorReading(DeviceSensorReading reading) {
    if (!mounted) return;
    _latestReading.value = reading;
    unawaited(_publishSensorReading(reading));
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
        onAbrirPainel: _openAdminDashboard,
        onNavigation: _publishNavigation,
      ),
    );
  }
}
