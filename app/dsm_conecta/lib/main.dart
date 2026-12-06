import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'models/device_sensor_reading.dart';
import 'screens/sensor_consent_page.dart';
import 'screens/dashboard_metrics_page.dart';
import 'screens/events_page.dart';
import 'screens/courses_page.dart';
import 'services/device_sensor_service.dart';
import 'services/catalog_service.dart';
import 'services/telemetry_service.dart';

void main() {
  runApp(const DsmConectaApp());
}

class DsmConectaApp extends StatefulWidget {
  const DsmConectaApp({
    super.key,
    this.onConsentChanged,
    this.telemetryService,
    this.catalogService,
  });

  final Future<void> Function(bool)? onConsentChanged;
  final TelemetryService? telemetryService;
  final CatalogService? catalogService;

  @override
  State<DsmConectaApp> createState() => _DsmConectaAppState();
}

class _DsmConectaAppState extends State<DsmConectaApp> {
  late final DeviceSensorService _sensorService;
  late final TelemetryService _telemetryService;
  late final CatalogService _catalogService;
  DeviceSensorReading? _latestReading;
  String? _sensorError;
  String? _telemetryError;
  bool _sensorConsentGiven = false;
  DateTime? _lastSensorEventAt;

  @override
  void initState() {
    super.initState();
    _telemetryService = widget.telemetryService ?? TelemetryService();
    _catalogService = widget.catalogService ?? CatalogService();
    _sensorService = DeviceSensorService(
      onReading: (reading) {
        if (mounted) {
          setState(() {
            _latestReading = reading;
          });
        }
        unawaited(_publishSensorReading(reading));
      },
    );
  }

  @override
  void dispose() {
    unawaited(_sensorService.stop());
    unawaited(_telemetryService.dispose());
    _catalogService.dispose();
    super.dispose();
  }

  Future<void> _handleConsentChanged(bool consentGiven) async {
    if (!consentGiven) {
      _sensorConsentGiven = false;
      _lastSensorEventAt = null;
      await _sensorService.stop();
      setState(() => _sensorError = null);
      return;
    }

    try {
      _sensorConsentGiven = true;
      await _sensorService.start();
      if (mounted) setState(() => _sensorError = null);
    } on SensorAccessException catch (error) {
      _sensorConsentGiven = false;
      await _sensorService.stop();
      if (mounted) setState(() => _sensorError = error.toString());
      rethrow;
    }
  }

  Future<void> _publishSensorReading(DeviceSensorReading reading) async {
    if (!_sensorConsentGiven) return;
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
      if (mounted) setState(() => _telemetryError = null);
    } on TelemetryException catch (error) {
      if (mounted) setState(() => _telemetryError = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DSM Conecta',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      ),
      home: _MainNavigation(
        sensorPage: SensorConsentPage(
          onConsentChanged: widget.onConsentChanged ?? _handleConsentChanged,
          latestReading: _latestReading,
          sensorError: _sensorError,
          telemetryError: _telemetryError,
        ),
        catalogService: _catalogService,
        onNavigation: _publishNavigation,
      ),
    );
  }
}

class _MainNavigation extends StatefulWidget {
  const _MainNavigation({
    required this.sensorPage,
    required this.catalogService,
    required this.onNavigation,
  });

  final Widget sensorPage;
  final CatalogService catalogService;
  final Future<void> Function(String) onNavigation;

  @override
  State<_MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<_MainNavigation> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    unawaited(widget.onNavigation('sensores'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          widget.sensorPage,
          const DashboardMetricsPage(),
          CoursesPage(service: widget.catalogService),
          EventsPage(service: widget.catalogService),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          if (index == _currentIndex) return;
          setState(() => _currentIndex = index);
          unawaited(
            widget.onNavigation(switch (index) {
              0 => 'sensores',
              1 => 'painel',
              2 => 'cursos',
              _ => 'eventos',
            }),
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.sensors_outlined),
            label: 'Sensores',
          ),
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Painel',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: 'Cursos',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Eventos',
          ),
        ],
      ),
    );
  }
}
