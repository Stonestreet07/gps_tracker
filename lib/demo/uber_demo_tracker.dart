import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../services/coban_tcp_client.dart';
import '../utils/coban_encoder.dart';

// =============================================================================
//  UBER DEMO TRACKER (SOPORTE HTTP Y RAW TCP COBAN PUERTO 5013)
// =============================================================================

class UberDemoTracker {
  UberDemoTracker({
    this.urlBase = 'http://127.0.0.1:8000/api',
    this.tcpHost = '127.0.0.1',
    this.tcpPort = 5013,
    this.usarTcpCrudo = false,
    this.imei = 'DEMO_CELULAR_01',
    this.distanceFilter = 2,
    this.onEstado,
    this.onReporteEnviado,
  });

  /// URL base para HTTP POST.
  final String urlBase;

  /// Host / IP para Socket TCP Crudo.
  final String tcpHost;

  /// Puerto TCP para Socket Crudo (5013).
  final int tcpPort;

  /// Si es `true`, transmite tramas de texto crudas por TCP socket (Coban).
  final bool usarTcpCrudo;

  /// IMEI del dispositivo.
  final String imei;

  /// Distancia mínima en metros para emitir actualización.
  final int distanceFilter;

  final void Function(String)? onEstado;
  final void Function(Map<String, dynamic>)? onReporteEnviado;

  StreamSubscription<Position>? _suscripcion;
  bool _rastreando = false;
  final CobanTcpClient _tcpClient = CobanTcpClient();

  Future<bool> _verificarPermisos() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      onEstado?.call('El GPS del teléfono está apagado.');
      return false;
    }

    LocationPermission permiso = await Geolocator.checkPermission();
    if (permiso == LocationPermission.deniedForever) {
      onEstado?.call('Permiso denegado permanentemente.');
      return false;
    }

    if (permiso == LocationPermission.denied) {
      permiso = await Geolocator.requestPermission();
      if (permiso == LocationPermission.denied) {
        onEstado?.call('Permiso de ubicación denegado.');
        return false;
      }
    }

    onEstado?.call('Permisos de ubicación concedidos.');
    return true;
  }

  Future<bool> iniciarDemo() async {
    if (_rastreando) {
      await detenerDemo();
    }

    final ok = await _verificarPermisos();
    if (!ok) return false;

    const settings = LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 2,
    );

    try {
      if (usarTcpCrudo) {
        onEstado?.call('Conectando Socket TCP crudo a $tcpHost:$tcpPort...');
      }

      _suscripcion = Geolocator.getPositionStream(
        locationSettings: settings,
      ).listen(
        _procesarPosicion,
        onError: (Object error) {
          onEstado?.call('Error en el stream de ubicación: $error');
        },
      );

      _rastreando = true;
      final modo = usarTcpCrudo ? 'RAW TCP (Puerto $tcpPort)' : 'HTTP API';
      onEstado?.call('Rastreo iniciado en modo $modo.');
      return true;
    } catch (e) {
      onEstado?.call('No se pudo iniciar el rastreo: $e');
      return false;
    }
  }

  Future<void> _procesarPosicion(Position posicion) async {
    final latitud = posicion.latitude;
    final longitud = posicion.longitude;
    final rumbo = posicion.heading.isNaN ? 0.0 : posicion.heading;
    final velocidadKmh = posicion.speed * 3.6;

    final payload = <String, dynamic>{
      'imei': imei,
      'latitud': latitud,
      'longitud': longitud,
      'rumbo': rumbo,
      'velocidad': velocidadKmh,
    };

    if (usarTcpCrudo) {
      await _enviarAlBackendTcp(latitud, longitud, velocidadKmh, payload);
    } else {
      await _enviarAlBackendHttp(payload);
    }
  }

  Future<void> _enviarAlBackendTcp(
    double latitud,
    double longitud,
    double velocidadKmh,
    Map<String, dynamic> payload,
  ) async {
    try {
      final tramaCoban = CobanEncoder.construirTramaCoban(
        imei: imei,
        latitud: latitud,
        longitud: longitud,
        velocidadKmh: velocidadKmh,
        ignicion: true,
      );

      final ok = await _tcpClient.enviarTramaRaw(
        host: tcpHost,
        port: tcpPort,
        tramaRaw: tramaCoban,
      );

      if (ok) {
        payload['trama_raw'] = tramaCoban.trim();
        onReporteEnviado?.call(payload);
      } else {
        onEstado?.call('Fallo de envío Socket TCP en $tcpHost:$tcpPort');
      }
    } catch (e) {
      onEstado?.call('Error TCP Socket: $e');
    }
  }

  Future<void> _enviarAlBackendHttp(Map<String, dynamic> payload) async {
    try {
      final uri = Uri.parse('$urlBase/reportes_gps');
      final respuesta = await http
          .post(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: _jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 8));

      if (respuesta.statusCode >= 200 && respuesta.statusCode < 300) {
        onReporteEnviado?.call(payload);
      } else {
        onEstado?.call(
          'Backend HTTP respondió ${respuesta.statusCode}: ${respuesta.body}',
        );
      }
    } catch (e) {
      onEstado?.call('Error de red HTTP: $e');
    }
  }

  Future<void> detenerDemo() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
    await _tcpClient.desconectar();
    _rastreando = false;
    onEstado?.call('Rastreo detenido.');
  }

  bool get estaRastreando => _rastreando;

  static String _jsonEncode(Map<String, dynamic> map) {
    final buffer = StringBuffer('{');
    var primero = true;
    map.forEach((key, value) {
      if (!primero) buffer.write(',');
      primero = false;
      buffer.write('"$key":');
      buffer.write(_valorJson(value));
    });
    buffer.write('}');
    return buffer.toString();
  }

  static String _valorJson(dynamic value) {
    if (value == null) return 'null';
    if (value is num) return value.toString();
    if (value is bool) return value.toString();
    return '"${value.toString().replaceAll('"', r'\"')}"';
  }
}
