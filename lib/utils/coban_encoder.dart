/// Helper para formatear coordenadas y datos GPS nativos del celular
/// a la trama cruda estándar del protocolo Coban TK103/TK303.
class CobanEncoder {
  CobanEncoder._();

  /// Convierte grados decimales a formato NMEA/Coban (DDMM.MMMM para Lat, DDDMM.MMMM para Lon).
  static String _formatLatitudCoban(double latitud) {
    final absLat = latitud.abs();
    final grados = absLat.floor();
    final minutos = (absLat - grados) * 60.0;

    final strGrados = grados.toString().padLeft(2, '0');
    final strMinutos = minutos.toStringAsFixed(4).padLeft(7, '0');

    return '$strGrados$strMinutos';
  }

  static String _formatLongitudCoban(double longitud) {
    final absLon = longitud.abs();
    final grados = absLon.floor();
    final minutos = (absLon - grados) * 60.0;

    final strGrados = grados.toString().padLeft(3, '0');
    final strMinutos = minutos.toStringAsFixed(4).padLeft(7, '0');

    return '$strGrados$strMinutos';
  }

  /// Formatea la fecha en formato Coban DDMMYY (ej. 140826)
  static String _formatFecha(DateTime fecha) {
    final d = fecha.day.toString().padLeft(2, '0');
    final m = fecha.month.toString().padLeft(2, '0');
    final y = (fecha.year % 100).toString().padLeft(2, '0');
    return '$d$m$y';
  }

  /// Formatea la hora en formato Coban HHMMSS (ej. 141900)
  static String _formatHora(DateTime fecha) {
    final h = fecha.hour.toString().padLeft(2, '0');
    final m = fecha.minute.toString().padLeft(2, '0');
    final s = fecha.second.toString().padLeft(2, '0');
    return '$h$m$s';
  }

  /// Construye la trama de texto cruda Coban completa.
  ///
  /// Ejemplo de salida:
  /// `##,imei:863030041234567,A,140826,H,141900,A,0858.1234,N,07931.5678,W,24.50,1;\n`
  static String construirTramaCoban({
    required String imei,
    required double latitud,
    required double longitud,
    required double velocidadKmh,
    bool ignicion = true,
    DateTime? fechaHora,
  }) {
    final now = fechaHora ?? DateTime.now();
    final fechaStr = _formatFecha(now);
    final horaStr = _formatHora(now);

    final latCoban = _formatLatitudCoban(latitud);
    final lonCoban = _formatLongitudCoban(longitud);

    final latDir = latitud >= 0 ? 'N' : 'S';
    final lonDir = longitud >= 0 ? 'E' : 'W';

    // Velocidad en nudos (1 km/h = 0.539957 nudos)
    final velNudos = (velocidadKmh * 0.539957).toStringAsFixed(2);
    final ignStr = ignicion ? '1' : '0';

    final imeiLimpio = imei.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');

    return '##,imei:$imeiLimpio,A,$fechaStr,H,$horaStr,A,$latCoban,$latDir,$lonCoban,$lonDir,$velNudos,$ignStr;\n';
  }
}
