import '../utils/parsers.dart';

/// Última ubicación conocida de un vehículo dentro del resumen de flota.
class UbicacionVehiculo {
  final double latitud;
  final double longitud;
  final double velocidad;
  final bool ignicion;
  final double? bearing;
  final DateTime? fechaHoraGps;

  const UbicacionVehiculo({
    required this.latitud,
    required this.longitud,
    required this.velocidad,
    required this.ignicion,
    this.bearing,
    this.fechaHoraGps,
  });

  /// Construye la ubicación desde el mapa JSON que devuelve la API.
  factory UbicacionVehiculo.fromJson(Map<String, dynamic> json) {
    return UbicacionVehiculo(
      latitud: toDoubleSafe(json['latitud']) ?? 0.0,
      longitud: toDoubleSafe(json['longitud']) ?? 0.0,
      velocidad: toDoubleSafe(json['velocidad']) ?? 0.0,
      ignicion: toBoolSafe(json['ignicion'], defaultValue: false),
      // Si el backend provee rumbo/heading (bearing o heading), se usa
      // directamente. Si no está presente, es null y la app lo calculará.
      bearing: toDoubleSafe(
        json['bearing'] ?? json['heading'] ?? json['rumbo'],
      ),
      fechaHoraGps: parseFlexibleDate(json['fecha_hora_gps']),
    );
  }
}

/// Vehículo de la flota tal como lo devuelve `GET /api/flota/resumen`.
class Vehiculo {
  final String imei;
  final bool online;
  final DateTime? ultimaConexion;
  final UbicacionVehiculo? ultimaUbicacion;

  const Vehiculo({
    required this.imei,
    required this.online,
    this.ultimaConexion,
    this.ultimaUbicacion,
  });

  /// Alias de lectura para la tarjeta. Si el backend incorporara un alias
  /// en el futuro, se puede ajustar desde aquí.
  String get alias => imei;

  /// Velocidad actual (último reporte) o 0 si no hay ubicación.
  double get velocidadActual => ultimaUbicacion?.velocidad ?? 0.0;

  /// Última hora de reporte (GPS) si existe.
  DateTime? get ultimoReporte => ultimaUbicacion?.fechaHoraGps;

  factory Vehiculo.fromJson(Map<String, dynamic> json) {
    final ubicacionJson = json['ultima_ubicacion'];
    return Vehiculo(
      imei: json['imei']?.toString() ?? 'DESCONOCIDO',
      online: toBoolSafe(json['online'], defaultValue: false),
      ultimaConexion: parseFlexibleDate(json['ultima_conexion']),
      ultimaUbicacion: ubicacionJson is Map<String, dynamic>
          ? UbicacionVehiculo.fromJson(ubicacionJson)
          : null,
    );
  }
}
