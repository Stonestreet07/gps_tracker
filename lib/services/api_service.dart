import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/historial_ruta.dart';
import '../models/vehiculo.dart';

/// Excepción personalizada para errores de red o de API.
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  const ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Cliente HTTP tipado para el backend FastAPI de GPS Tracker.
class ApiService {
  ApiService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Obtiene el resumen de la flota: vehículos, estado online/offline,
  /// última conexión y última coordenada.
  ///
  /// `GET /api/flota/resumen`
  Future<List<Vehiculo>> getResumenFlota() async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}/flota/resumen');
    final response = await _get(uri);

    final body = _decodeMap(response);

    final rawVehiculos = body['vehiculos'];
    if (rawVehiculos is! List) {
      throw const ApiException('La respuesta no contiene el listado de vehículos.');
    }

    final vehiculos = <Vehiculo>[];
    for (final item in rawVehiculos) {
      if (item is Map<String, dynamic>) {
        vehiculos.add(Vehiculo.fromJson(item));
      } else if (item is Map) {
        vehiculos.add(Vehiculo.fromJson(Map<String, dynamic>.from(item)));
      }
    }
    return vehiculos;
  }

/// Obtiene el historial de ruta de un vehículo con sus métricas.
  ///
  /// `GET /api/vehiculos/{imei}/historial`
  ///
  /// Si se proporcionan [fechaInicio] y [fechaFin], se filtra la ruta
  /// a ese rango de fechas (útil para ver la ruta de un día concreto).
  Future<HistorialRuta> getHistorialRuta(
    String imei, {
    DateTime? fechaInicio,
    DateTime? fechaFin,
  }) async {
    var uri = Uri.parse('${AppConfig.apiBaseUrl}/vehiculos/$imei/historial');

    // Agregar filtros de fecha si se proporcionan.
    if (fechaInicio != null || fechaFin != null) {
      final params = <String, String>{};
      if (fechaInicio != null) {
        params['fecha_inicio'] = _formatFechaApi(fechaInicio);
      }
      if (fechaFin != null) {
        params['fecha_fin'] = _formatFechaApi(fechaFin);
      }
      uri = uri.replace(queryParameters: params);
    }

    final response = await _get(uri);

    final body = _decodeMap(response);
    return HistorialRuta.fromJson(body);
  }

  /// Da formato de fecha compatible con el backend: `YYYY-MM-DD HH:MM:SS`.
  String _formatFechaApi(DateTime fecha) {
    final y = fecha.year.toString().padLeft(4, '0');
    final m = fecha.month.toString().padLeft(2, '0');
    final d = fecha.day.toString().padLeft(2, '0');
    final hh = fecha.hour.toString().padLeft(2, '0');
    final mm = fecha.minute.toString().padLeft(2, '0');
    final ss = fecha.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }

/// Encabezados comunes para todas las peticiones.
  static const Map<String, String> _headers = {
    'Content-Type': 'application/json',
    // Evita la página de advertencia intermedia de Ngrok en peticiones
    // realizadas desde navegador (Flutter Web) o clientes HTTP.
    'ngrok-skip-browser-warning': 'true',
  };

  /// Ejecuta una petición GET con timeout y validación de estado HTTP.
  Future<http.Response> _get(Uri uri) async {
    try {
      final response = await _client
          .get(uri, headers: _headers)
          .timeout(AppConfig.requestTimeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(
          'Error HTTP ${response.statusCode} al consultar ${uri.path}',
          statusCode: response.statusCode,
        );
      }
      return response;
    } on ApiException {
      rethrow;
    } on http.ClientException catch (e) {
      throw ApiException('No se pudo conectar con el servidor: ${e.message}');
    } catch (e) {
      throw ApiException('Error de red o timeout al consultar el servidor: $e');
    }
  }

  /// Decodifica el cuerpo JSON como un mapa, manejando cuerpos vacíos.
  Map<String, dynamic> _decodeMap(http.Response response) {
    final text = response.body.trim();
    if (text.isEmpty) {
      throw const ApiException('El servidor devolvió una respuesta vacía.');
    }
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const ApiException('La respuesta del servidor no es un objeto JSON válido.');
  }
}
