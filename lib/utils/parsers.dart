import 'package:intl/intl.dart';

/// Convierte de forma segura un valor dinámico a [double] sin lanzar
/// excepciones. Devuelve `null` si el valor no es convertible.
double? toDoubleSafe(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return double.tryParse(text);
}

/// Convierte de forma segura un valor dinámico a [bool].
bool toBoolSafe(dynamic value, {bool defaultValue = false}) {
  if (value == null) return defaultValue;
  if (value is bool) return value;
  final text = value.toString().trim().toLowerCase();
  if (text == 'true' || text == '1' || text == 't' || text == 'yes') {
    return true;
  }
  if (text == 'false' || text == '0' || text == 'f' || text == 'no') {
    return false;
  }
  return defaultValue;
}

/// Parsea fechas en formatos flexibles tolerando las que suele devolver
/// el backend (ISO-8601 y `"yyyy-MM-dd HH:mm:ss"` con o sin microsegundos).
/// Devuelve `null` si no se puede interpretar la fecha.
DateTime? parseFlexibleDate(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;

  // ISO-8601 completo ("2025-01-15T10:30:00" o "2025-01-15T10:30:00.123456")
  final iso = DateTime.tryParse(text);
  if (iso != null) return iso.toLocal();

  // PostgreSQL suele devolver "2025-01-15 10:30:00.123456"
  final spaced = DateTime.tryParse(text.replaceFirst(' ', 'T'));
  if (spaced != null) return spaced.toLocal();

  // Formatos adicionales como respaldo
  const formats = ['yyyy-MM-dd HH:mm:ss', 'dd/MM/yyyy HH:mm:ss'];
  for (final format in formats) {
    try {
      return DateFormat(format).parse(text);
    } catch (_) {
      // Intentar con el siguiente formato
    }
  }
  return null;
}

/// Formatea una fecha como `dd/MM/yyyy HH:mm:ss`.
String formatearFecha(DateTime? fecha) {
  if (fecha == null) return '—';
  return DateFormat('dd/MM/yyyy HH:mm:ss').format(fecha);
}

/// Formatea una fecha de forma relativa ("Hace 5 s", "Hace 2 min", etc.)
String formatRelativeTime(DateTime? fecha) {
  if (fecha == null) return 'Sin registro';
  final diferencia = DateTime.now().difference(fecha);

  if (diferencia.inSeconds < 10) {
    return 'Hace un momento';
  } else if (diferencia.inSeconds < 60) {
    return 'Hace ${diferencia.inSeconds} s';
  } else if (diferencia.inMinutes < 60) {
    return 'Hace ${diferencia.inMinutes} min';
  } else if (diferencia.inHours < 24) {
    return 'Hace ${diferencia.inHours} h';
  } else {
    return DateFormat('dd/MM HH:mm').format(fecha);
  }
}
