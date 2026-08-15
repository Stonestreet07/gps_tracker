import 'package:flutter/material.dart';

import 'uber_demo_tracker.dart';

// =============================================================================
//  PANTALLA DE DEMO (SOPORTE HTTP Y RAW TCP COBAN PUERTO 5013)
// =============================================================================

class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  late final TextEditingController _hostController;
  late final TextEditingController _portController;
  late final TextEditingController _imeiController;

  bool _usarTcpCrudo = false;
  UberDemoTracker? _tracker;
  bool _rastreando = false;
  String _estado = 'Listo';
  final List<String> _log = [];

  @override
  void initState() {
    super.initState();
    _hostController = TextEditingController(text: '192.168.50.183');
    _portController = TextEditingController(text: '5013');
    _imeiController = TextEditingController(text: '863030041234567');
  }

  @override
  void dispose() {
    _tracker?.detenerDemo();
    _hostController.dispose();
    _portController.dispose();
    _imeiController.dispose();
    super.dispose();
  }

  void _inicializarTracker() {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim()) ?? 5013;
    final imei = _imeiController.text.trim();

    _tracker = UberDemoTracker(
      usarTcpCrudo: _usarTcpCrudo,
      urlBase: 'http://$host:8001/api',
      tcpHost: host,
      tcpPort: port,
      imei: imei,
      onEstado: (msg) {
        if (!mounted) return;
        setState(() {
          _estado = msg;
          _log.add('[estado] $msg');
        });
      },
      onReporteEnviado: (reporte) {
        if (!mounted) return;
        setState(() {
          if (_usarTcpCrudo && reporte.containsKey('trama_raw')) {
            _log.add('📡 TCP RAW enviado: ${reporte['trama_raw']}');
          } else {
            _log.add(
              '📡 HTTP enviado: lat=${(reporte['latitud'] as double).toStringAsFixed(5)} '
              'lon=${(reporte['longitud'] as double).toStringAsFixed(5)} '
              'vel=${(reporte['velocidad'] as double).toStringAsFixed(1)} km/h',
            );
          }
        });
      },
    );
  }

  Future<void> _toggleRastreo() async {
    if (_rastreando) {
      await _tracker?.detenerDemo();
      setState(() => _rastreando = false);
    } else {
      _inicializarTracker();
      final ok = await _tracker!.iniciarDemo();
      setState(() => _rastreando = ok);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emulador GPS Celular'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Selector de Modo: HTTP vs RAW TCP COBAN
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('HTTP Web API'),
                  icon: Icon(Icons.http),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('RAW TCP Coban'),
                  icon: Icon(Icons.settings_input_component),
                ),
              ],
              selected: {_usarTcpCrudo},
              onSelectionChanged: _rastreando
                  ? null
                  : (selection) {
                      setState(() {
                        _usarTcpCrudo = selection.first;
                        if (_usarTcpCrudo) {
                          _portController.text = '5013';
                        } else {
                          _portController.text = '8001';
                        }
                      });
                    },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _hostController,
                    enabled: !_rastreando,
                    decoration: const InputDecoration(
                      labelText: 'IP / Host de la PC',
                      hintText: '192.168.50.183',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _portController,
                    enabled: !_rastreando,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Puerto',
                      hintText: _usarTcpCrudo ? '5013' : '8001',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _imeiController,
              enabled: !_rastreando,
              decoration: const InputDecoration(
                labelText: 'IMEI del Dispositivo',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _toggleRastreo,
              icon: Icon(_rastreando ? Icons.stop : Icons.play_arrow),
              label: Text(
                _rastreando
                    ? 'Detener Emulador'
                    : (_usarTcpCrudo
                        ? 'Iniciar Emulador RAW TCP (Puerto 5013)'
                        : 'Iniciar Emulador HTTP API'),
              ),
              style: FilledButton.styleFrom(
                backgroundColor:
                    _rastreando ? Colors.redAccent : Colors.indigo,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    _rastreando ? Icons.gps_fixed : Icons.gps_off,
                    color: _rastreando ? Colors.green : Colors.grey,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _estado,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black87,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: _log.isEmpty
                    ? const Center(
                        child: Text(
                          'El historial de tramas enviadas aparecerá aquí.\n'
                          'Camina con el teléfono para transmitir en vivo.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _log.length,
                        itemBuilder: (context, index) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              _log[index],
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: Colors.greenAccent,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
