import 'package:material_ui/material_ui.dart';

import '../models/device_sensor_reading.dart';
import '../services/device_sensor_service.dart';

class SensorConsentPage extends StatefulWidget {
  const SensorConsentPage({
    super.key,
    required this.onConsentChanged,
    this.onOpenDashboard,
    this.initialConsent = false,
    this.latestReading,
    this.sensorError,
    this.telemetryError,
  });

  final Future<void> Function(bool) onConsentChanged;
  final VoidCallback? onOpenDashboard;
  final bool initialConsent;
  final DeviceSensorReading? latestReading;
  final String? sensorError;
  final String? telemetryError;

  @override
  State<SensorConsentPage> createState() => _SensorConsentPageState();
}

class _SensorConsentPageState extends State<SensorConsentPage> {
  late bool _hasReadTerms = widget.initialConsent;
  late bool _consentGiven = widget.initialConsent;
  bool _isUpdatingConsent = false;
  String? _consentError;

  Future<void> _updateConsent(bool value) async {
    setState(() {
      _isUpdatingConsent = true;
      _consentError = null;
    });

    try {
      await widget.onConsentChanged(value);
      if (mounted) {
        setState(() {
          _consentGiven = value;
          _isUpdatingConsent = false;
          if (!value) _hasReadTerms = false;
        });
      }
    } on SensorAccessException catch (error) {
      if (mounted) {
        setState(() {
          _consentGiven = false;
          _isUpdatingConsent = false;
          _consentError = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Uso dos sensores'),
        actions: [
          if (widget.onOpenDashboard != null)
            IconButton(
              tooltip: 'Abrir painel de análises',
              onPressed: widget.onOpenDashboard,
              icon: const Icon(Icons.analytics_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Icon(
              Icons.sensors_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 20),
            Text(
              'Consentimento para coleta',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              'O DSM Conecta pode usar sensores do dispositivo para '
              'produzir dados de telemetria da aplicação.',
            ),
            const SizedBox(height: 20),
            const _SensorInfoTile(
              icon: Icons.location_on_outlined,
              title: 'Localização aproximada',
              description:
                  'Usada para validar a proximidade do visitante ao evento.',
            ),
            const _SensorInfoTile(
              icon: Icons.light_mode_outlined,
              title: 'Luminosidade',
              description: 'Usada para registrar a intensidade de luz detectada pelo aparelho.',
            ),
            const _SensorInfoTile(
              icon: Icons.screen_rotation_outlined,
              title: 'Movimento',
              description:
                  'Usado para registrar variações captadas pelo acelerômetro.',
            ),
            const SizedBox(height: 12),
            const Text(
              'Ao autorizar, a plataforma e os horários de início e fim da '
              'sessão serão registrados. Com o consentimento, localização '
              'aproximada, luminosidade e movimento serão enviados à API e '
              'armazenados no banco no máximo uma vez por minuto. Você pode '
              'revogar o envio dos sensores a qualquer momento.',
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const Key('sensor-consent-checkbox'),
              contentPadding: EdgeInsets.zero,
              value: _hasReadTerms,
              onChanged: _consentGiven
                  ? null
                  : (value) {
                      setState(() => _hasReadTerms = value ?? false);
                    },
              title: const Text(
                'Autorizo o registro da sessão e o envio dos sensores '
                'descritos acima.',
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _hasReadTerms && !_consentGiven && !_isUpdatingConsent
                  ? () => _updateConsent(true)
                  : null,
              child: const Text('Autorizar uso dos sensores'),
            ),
            OutlinedButton(
              onPressed: _consentGiven && !_isUpdatingConsent
                  ? () => _updateConsent(false)
                  : null,
              child: const Text('Revogar consentimento'),
            ),
            const SizedBox(height: 12),
            Text(
              _consentGiven
                  ? 'Consentimento concedido. A integração dos sensores '
                        'poderá ser iniciada.'
                  : 'Consentimento não concedido. Nenhum sensor será iniciado.',
              style: TextStyle(
                color: _consentGiven
                    ? Colors.green.shade700
                    : Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (widget.sensorError != null) ...[
              const SizedBox(height: 12),
              Text(
                'Não foi possível iniciar a coleta: ${widget.sensorError}',
                style: TextStyle(color: Colors.red.shade700),
              ),
            ],
            if (widget.telemetryError != null) ...[
              const SizedBox(height: 12),
              Text(
                'Telemetria indisponível: ${widget.telemetryError}',
                style: TextStyle(color: Colors.red.shade700),
              ),
            ],
            if (_consentError != null)
              Text(
                'Consentimento não aplicado: $_consentError',
                style: TextStyle(color: Colors.red.shade700),
              ),
            if (_consentGiven && widget.latestReading != null)
              _LatestReading(reading: widget.latestReading!),
          ],
        ),
      ),
    );
  }
}

class _LatestReading extends StatelessWidget {
  const _LatestReading({required this.reading});

  final DeviceSensorReading reading;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 20),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Última leitura',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text('Horário: ${reading.generatedAt.toLocal()}'),
            if (reading.latitude != null)
              Text(
                'Localização: ${reading.latitude!.toStringAsFixed(5)}, '
                '${reading.longitude!.toStringAsFixed(5)} '
                '(±${reading.accuracyMeters?.toStringAsFixed(1)} m)',
              ),
            Text('Luminosidade: ${reading.lux ?? 'indisponível'} lux'),
            Text(
              'Movimento: '
              '${reading.accelerometerX?.toStringAsFixed(2) ?? '-'}, '
              '${reading.accelerometerY?.toStringAsFixed(2) ?? '-'}, '
              '${reading.accelerometerZ?.toStringAsFixed(2) ?? '-'} m/s²',
            ),
          ],
        ),
      ),
    );
  }
}

class _SensorInfoTile extends StatelessWidget {
  const _SensorInfoTile({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(description),
    );
  }
}
