import 'dart:async';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../demo/demo_screen.dart'; // SOLO DEMO (eliminar luego)
import '../models/vehiculo.dart';
import '../services/api_service.dart';
import '../utils/parsers.dart';
import 'map_screen.dart';

/// Pantalla principal: listado de la flota de vehículos.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService();

  List<Vehiculo> _vehiculos = [];
  bool _cargando = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _cargarFlota();

    _timer = Timer.periodic(AppConfig.refreshInterval, (_) {
      _refrescarEnSegundoPlano();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cargarFlota() async {
    setState(() {
      _cargando = true;
    });

    try {
      final vehiculos = await _apiService.getResumenFlota();
      if (!mounted) return;
      setState(() {
        _vehiculos = vehiculos;
        _cargando = false;
      });
    } on ApiException catch (e) {
      _mostrarError(e.message);
    } catch (e) {
      _mostrarError('Error inesperado: $e');
    }
  }

  Future<void> _refrescarEnSegundoPlano() async {
    try {
      final vehiculos = await _apiService.getResumenFlota();
      if (!mounted) return;
      setState(() {
        _vehiculos = vehiculos;
      });
    } catch (_) {
      // Ignorar errores transitorios de red en refresco secundario
    }
  }

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    setState(() {
      _cargando = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _abrirMapa(Vehiculo vehiculo) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MapScreen(imei: vehiculo.imei),
      ),
    );
  }

  void _abrirDemo() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const DemoScreen()),
    );
  }

  void _mostrarInfoServidor() {
    final controller = TextEditingController(text: AppConfig.apiBaseUrl);

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Configuración IP del Servidor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Ingresa la URL base de tu backend FastAPI (puerto 8000):',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'URL / IP del Backend',
                hintText: 'http://192.168.1.50:8000/api',
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '📱 Para rastrear desde tu celular:',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Abre Safari/Chrome en tu teléfono e ingresa a:\n'
                    'http://<IP_DE_TU_PC>:8001/celular',
                    style: TextStyle(fontSize: 11, color: Colors.blueAccent),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                AppConfig.setApiBaseUrl(controller.text);
                Navigator.of(context).pop();
                _cargarFlota();
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mi Flota GPS'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Demo GPS celular',
            onPressed: _abrirDemo,
            icon: const Icon(Icons.smartphone),
          ),
          IconButton(
            tooltip: 'Configurar servidor IP',
            onPressed: _mostrarInfoServidor,
            icon: const Icon(Icons.settings_ethernet),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _cargarFlota,
      child: _vehiculos.isEmpty
          ? _buildVacio()
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: _vehiculos.length,
              itemBuilder: (context, index) {
                final vehiculo = _vehiculos[index];
                return _VehiculoCard(
                  vehiculo: vehiculo,
                  onTap: () => _abrirMapa(vehiculo),
                );
              },
            ),
    );
  }

  Widget _buildVacio() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 60),
        const Icon(
          Icons.directions_car_outlined,
          size: 80,
          color: Colors.grey,
        ),
        const SizedBox(height: 16),
        const Text(
          'No hay vehículos reportando',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'Inicia el rastreador en tu celular abriendo http://<IP_PC>:8001/celular o presiona el botón del celular arriba.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: ElevatedButton.icon(
            onPressed: _mostrarInfoServidor,
            icon: const Icon(Icons.settings_ethernet),
            label: const Text('Configurar IP de la PC'),
          ),
        ),
      ],
    );
  }
}

class _VehiculoCard extends StatelessWidget {
  final Vehiculo vehiculo;
  final VoidCallback onTap;

  const _VehiculoCard({required this.vehiculo, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final estadoColor = vehiculo.online ? Colors.green : Colors.red;
    final velocidad = vehiculo.velocidadActual;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: estadoColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.directions_car,
                  color: estadoColor,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          vehiculo.imei,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: estadoColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            vehiculo.online ? 'EN VIVO' : 'DESCONECTADO',
                            style: TextStyle(
                              color: estadoColor,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Última conexión: ${formatRelativeTime(vehiculo.ultimaConexion)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    if (vehiculo.ultimaUbicacion != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '📍 ${vehiculo.ultimaUbicacion!.latitud.toStringAsFixed(5)}, ${vehiculo.ultimaUbicacion!.longitud.toStringAsFixed(5)} • ${velocidad.toStringAsFixed(1)} km/h',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.blueAccent,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.grey),
            ],
          ),
        ),
      ),
    );
  }
}
