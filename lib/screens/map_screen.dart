import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';

import '../config/app_config.dart';
import '../models/historial_ruta.dart';
import '../models/vehiculo.dart';
import '../services/api_service.dart';
import '../utils/bearing.dart';

/// Pantalla de mapa con trazado de ruta Polyline en tiempo real.
///
/// - Carga el historial inicial y dibuja la línea de la ruta (Polyline).
/// - En cada tick del temporizador (_refrescarPosicionEnTiempoReal), consulta
///   los datos del servidor. Si hay una nueva posición, **la agrega a la Polyline**
///   extendiendo el trazo del mapa en vivo.
/// - Calcula el rumbo (bearing) para rotar el icono de navegación en la dirección real.
class MapScreen extends StatefulWidget {
  final String imei;

  const MapScreen({super.key, required this.imei});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final ApiService _apiService = ApiService();
  final MapController _mapController = MapController();

  HistorialRuta? _historial;
  bool _cargando = true;
  bool _centrarInicialHecho = false;
  Timer? _timer;

  // --- Estado para el marcador y trazado en vivo ---
  LatLng? _posicionActual;
  double _bearingActual = 0.0;

  // Fecha seleccionada para filtrar la ruta del día (por defecto hoy)
  DateTime? _fechaSeleccionada;

  @override
  void initState() {
    super.initState();
    _fechaSeleccionada = DateTime.now();
    _cargarHistorial();

    // Refresco periódico cada X segundos
    _timer = Timer.periodic(AppConfig.refreshInterval, (_) {
      _refrescarPosicionEnTiempoReal();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  /// Refresca la posición del vehículo y extiende la Polyline en vivo.
  Future<void> _refrescarPosicionEnTiempoReal() async {
    try {
      final flota = await _apiService.getResumenFlota();
      if (!mounted) return;

      final vehiculo = flota.firstWhere(
        (v) => v.imei == widget.imei,
        orElse: () => flota.isNotEmpty ? flota.first : _vehiculoVacio(),
      );

      final ubicacion = vehiculo.ultimaUbicacion;
      if (ubicacion == null) return;

      final nuevaPos = LatLng(ubicacion.latitud, ubicacion.longitud);

      setState(() {
        final posAnterior = _posicionActual;

        // Si la posición cambió o si la lista de puntos está vacía
        if (posAnterior == null ||
            posAnterior.latitude != nuevaPos.latitude ||
            posAnterior.longitude != nuevaPos.longitude) {
          
          // 1. Calcular Rumbo (bearing)
          if (posAnterior != null) {
            _bearingActual = ubicacion.bearing ??
                calcularBearing(
                  posAnterior.latitude,
                  posAnterior.longitude,
                  nuevaPos.latitude,
                  nuevaPos.longitude,
                );
          }

          _posicionActual = nuevaPos;

          // 2. Extender dinámicamente la Polyline agregando el nuevo punto al historial vivo
          if (_historial != null) {
            final puntosActuales = List<PuntoRuta>.from(_historial!.puntos);

            // Verificar si el último punto cargado es distinto
            bool esNuevoPunto = puntosActuales.isEmpty ||
                (puntosActuales.last.latitud != nuevaPos.latitude ||
                    puntosActuales.last.longitud != nuevaPos.longitude);

            if (esNuevoPunto) {
              final nuevoPunto = PuntoRuta(
                latitud: nuevaPos.latitude,
                longitud: nuevaPos.longitude,
                velocidad: ubicacion.velocidad,
                ignicion: ubicacion.ignicion,
                fechaHora: ubicacion.fechaHoraGps ?? DateTime.now(),
              );

              puntosActuales.add(nuevoPunto);

              // Recalcular métricas acumuladas en tiempo real
              double distanciaExtra = 0.0;
              if (puntosActuales.length >= 2) {
                final penultimo = puntosActuales[puntosActuales.length - 2];
                distanciaExtra = _calcularDistanciaKm(
                  penultimo.latitud,
                  penultimo.longitud,
                  nuevaPos.latitude,
                  nuevaPos.longitude,
                );
              }

              final nuevaDistancia = _historial!.distanciaTotalKm + distanciaExtra;
              final nuevaVelMax = math.max(_historial!.velocidadMaximaKmh, ubicacion.velocidad);

              double sumaVel = 0;
              for (var p in puntosActuales) {
                sumaVel += p.velocidad;
              }
              final nuevaVelProm = sumaVel / puntosActuales.length;

              _historial = HistorialRuta(
                imei: _historial!.imei,
                totalPuntos: puntosActuales.length,
                distanciaTotalKm: nuevaDistancia,
                velocidadMaximaKmh: nuevaVelMax,
                velocidadPromedioKmh: nuevaVelProm,
                puntos: puntosActuales,
              );
            }
          }
        }
      });
    } catch (_) {
      // Ignorar errores transitorios de red durante auto-refresh
    }
  }

  /// Calcula la distancia haversine en kilómetros entre dos puntos
  double _calcularDistanciaKm(double lat1, double lon1, double lat2, double lon2) {
    const R = 6371.0;
    final dLat = (lat2 - lat1) * math.pi / 180.0;
    final dLon = (lon2 - lon1) * math.pi / 180.0;
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1 * math.pi / 180.0) *
            math.cos(lat2 * math.pi / 180.0) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return R * c;
  }

  Vehiculo _vehiculoVacio() => Vehiculo(
        imei: widget.imei,
        online: false,
        ultimaUbicacion: null,
      );

  DateTime _inicioDeDia(DateTime fecha) =>
      DateTime(fecha.year, fecha.month, fecha.day, 0, 0, 0);

  DateTime _finDeDia(DateTime fecha) =>
      DateTime(fecha.year, fecha.month, fecha.day, 23, 59, 59);

  Future<void> _cargarHistorial() async {
    setState(() {
      _cargando = true;
      _centrarInicialHecho = false;
    });

    final fechaTarget = _fechaSeleccionada ?? DateTime.now();

    try {
      final historial = await _apiService.getHistorialRuta(
        widget.imei,
        fechaInicio: _inicioDeDia(fechaTarget),
        fechaFin: _finDeDia(fechaTarget),
      );
      if (!mounted) return;
      setState(() {
        _historial = historial;
        _cargando = false;
        if (historial.ultimoPunto != null) {
          _posicionActual = historial.ultimoPunto!.latLng;
        }
      });
      _centrarEnVehiculo();
    } on ApiException catch (e) {
      _mostrarError(e.message);
    } catch (e) {
      _mostrarError('Error al cargar historial: $e');
    }
  }

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    setState(() => _cargando = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _seleccionarFecha() async {
    final ahora = DateTime.now();
    final fecha = await showDatePicker(
      context: context,
      initialDate: _fechaSeleccionada ?? ahora,
      firstDate: DateTime(ahora.year - 1),
      lastDate: ahora,
      helpText: 'Selecciona el día del recorrido',
      cancelText: 'Cancelar',
      confirmText: 'Ver ruta',
    );
    if (fecha == null) return;

    setState(() {
      _fechaSeleccionada = fecha;
    });
    await _cargarHistorial();
  }

  Future<void> _limpiarFiltro() async {
    setState(() {
      _fechaSeleccionada = null;
    });
    await _cargarHistorial();
  }

  void _centrarEnVehiculo() {
    final punto = _posicionActual ?? _historial?.ultimoPunto?.latLng;
    if (punto == null || !mounted) return;

    if (!_centrarInicialHecho) {
      _centrarInicialHecho = true;
      _mapController.move(punto, 16.0);
    } else {
      _mapController.move(punto, _mapController.camera.zoom);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hayFiltro = _fechaSeleccionada != null;

    return Scaffold(
      appBar: AppBar(
        title: Text('Vehículo ${widget.imei}'),
        centerTitle: true,
        actions: [
          if (hayFiltro)
            IconButton(
              tooltip: 'Ver todo el historial',
              onPressed: _limpiarFiltro,
              icon: const Icon(Icons.filter_alt_off_outlined),
            ),
        ],
      ),
      floatingActionButton: _cargando
          ? null
          : FloatingActionButton(
              onPressed: _centrarEnVehiculo,
              tooltip: 'Centrar en el vehículo',
              child: const Icon(Icons.my_location),
            ),
      body: Stack(
        children: [
          _buildMapa(),
          if (_cargando)
            const Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
          if (!_cargando && _historial != null)
            Positioned(
              left: 12,
              right: 12,
              bottom: 16,
              child: _MetricasPanel(historial: _historial!),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _seleccionarFecha,
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    hayFiltro
                        ? 'Ruta: ${DateFormat('dd/MM/yyyy').format(_fechaSeleccionada!)}'
                        : 'Seleccionar día',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapa() {
    final historial = _historial;
    final ultimo = _posicionActual ?? historial?.ultimoPunto?.latLng;
    final puntosPolyline = historial?.puntos.map((p) => p.latLng).toList() ?? [];

    // Marcadores: Inicio de ruta + Posición en movimiento
    final List<Marker> marcadores = [];

    // Punto de Inicio (si hay historial)
    if (puntosPolyline.isNotEmpty) {
      marcadores.add(
        Marker(
          point: puntosPolyline.first,
          width: 36,
          height: 36,
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.green,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Colors.black45, blurRadius: 4)],
            ),
            child: const Icon(Icons.play_arrow, color: Colors.white, size: 22),
          ),
        ),
      );
    }

    // Marcador Posición Actual (Vehículo en vivo con flecha rotando)
    if (ultimo != null) {
      marcadores.add(
        Marker(
          point: ultimo,
          width: 80,
          height: 80,
          child: _VehiculoMarker(bearing: _bearingActual),
        ),
      );
    }

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: ultimo ?? const LatLng(8.8537, -79.7547),
        initialZoom: 16.0,
        minZoom: 3,
        maxZoom: 19,
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: AppConfig.tileUrl,
          userAgentPackageName: AppConfig.tileUserAgent,
          maxZoom: 19,
        ),

        // Trazado de Polyline (Línea continua en tiempo real)
        if (puntosPolyline.isNotEmpty)
          PolylineLayer(
            polylines: [
              // Sombra / Borde exterior de la línea
              Polyline(
                points: puntosPolyline,
                strokeWidth: 7.0,
                color: Colors.black38,
              ),
              // Línea principal brillante estilo Uber
              Polyline(
                points: puntosPolyline,
                strokeWidth: 4.5,
                color: Colors.blueAccent,
              ),
            ],
          ),

        MarkerLayer(markers: marcadores),
      ],
    );
  }
}

/// Marcador animado/rotatorio del vehículo.
class _VehiculoMarker extends StatelessWidget {
  final double bearing;

  const _VehiculoMarker({required this.bearing});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            angle: bearing * math.pi / 180.0,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.indigoAccent,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(color: Colors.black45, blurRadius: 8, offset: Offset(0, 3)),
                ],
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.navigation, color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panel flotante de métricas en tiempo real.
class _MetricasPanel extends StatelessWidget {
  final HistorialRuta historial;

  const _MetricasPanel({required this.historial});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.route,
                size: 20,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Resumen de Recorrido (${historial.totalPuntos} puntos)',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Metrica(
                  icon: Icons.straighten,
                  color: Colors.blue,
                  valor: '${historial.distanciaTotalKm.toStringAsFixed(2)} km',
                  etiqueta: 'Distancia',
                ),
              ),
              Expanded(
                child: _Metrica(
                  icon: Icons.speed,
                  color: Colors.orange,
                  valor: '${historial.velocidadMaximaKmh.toStringAsFixed(1)} km/h',
                  etiqueta: 'Máxima',
                ),
              ),
              Expanded(
                child: _Metrica(
                  icon: Icons.av_timer,
                  color: Colors.teal,
                  valor: '${historial.velocidadPromedioKmh.toStringAsFixed(1)} km/h',
                  etiqueta: 'Promedio',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Metrica extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String valor;
  final String etiqueta;

  const _Metrica({
    required this.icon,
    required this.color,
    required this.valor,
    required this.etiqueta,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          valor,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          textAlign: TextAlign.center,
        ),
        Text(
          etiqueta,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
