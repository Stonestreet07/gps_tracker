import 'package:latlong2/latlong.dart';

import '../utils/parsers.dart';

/// Punto individual del recorrido trazado.
class PuntoRuta {
  final double latitud;
  final double longitud;
  final double velocidad;
  final bool ignicion;
  final DateTime? fechaHora;

  const PuntoRuta({
    required this.latitud,
    required this.longitud,
    required this.velocidad,
    required this.ignicion,
    this.fechaHora,
  });

  /// Devuelve la coordenada lista para usarse en `flutter_map`.
  LatLng get latLng => LatLng(latitud, longitud);

  factory PuntoRuta.fromJson(Map<String, dynamic> json) {
    return PuntoRuta(
      latitud: toDoubleSafe(json['latitud']) ?? 0.0,
      longitud: toDoubleSafe(json['longitud']) ?? 0.0,
      velocidad: toDoubleSafe(json['velocidad']) ?? 0.0,
      ignicion: toBoolSafe(json['ignicion'], defaultValue: true),
      fechaHora: parseFlexibleDate(json['fecha_hora'] ?? json['fecha_hora_gps']),
    );
  }
}

/// Historial de ruta completo tal como lo devuelve
/// `GET /api/vehiculos/{imei}/historial`.
class HistorialRuta {
  final String imei;
  final int totalPuntos;
  final double distanciaTotalKm;
  final double velocidadMaximaKmh;
  final double velocidadPromedioKmh;
  final List<PuntoRuta> puntos;

  const HistorialRuta({
    required this.imei,
    required this.totalPuntos,
    required this.distanciaTotalKm,
    required this.velocidadMaximaKmh,
    required this.velocidadPromedioKmh,
    required this.puntos,
  });

  bool get tienePuntos => puntos.isNotEmpty;

  /// Último punto del recorrido (posición actual del vehículo).
  PuntoRuta? get ultimoPunto =>
      puntos.isEmpty ? null : puntos.last;

  factory HistorialRuta.fromJson(Map<String, dynamic> json) {
    final rawPuntos = json['puntos'];
    final listaPuntos = <PuntoRuta>[];

    if (rawPuntos is List) {
      for (final item in rawPuntos) {
        if (item is Map<String, dynamic>) {
          listaPuntos.add(PuntoRuta.fromJson(item));
        } else if (item is Map) {
          listaPuntos.add(
            PuntoRuta.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    return HistorialRuta(
      imei: json['imei']?.toString() ?? '',
      totalPuntos: (json['total_puntos'] as num?)?.toInt() ?? listaPuntos.length,
      distanciaTotalKm: toDoubleSafe(json['distancia_total_km']) ?? 0.0,
      velocidadMaximaKmh: toDoubleSafe(json['velocidad_maxima_kmh']) ?? 0.0,
      velocidadPromedioKmh: toDoubleSafe(json['velocidad_promedio_kmh']) ?? 0.0,
      puntos: listaPuntos,
    );
  }
}
