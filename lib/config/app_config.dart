/// Configuración global de la aplicación.
class AppConfig {
  AppConfig._();

  static String _customApiBaseUrl = 'http://127.0.0.1:8000/api';

  /// URL base de la API FastAPI.
  static String get apiBaseUrl => _customApiBaseUrl;

  /// Permite cambiar la URL base en tiempo de ejecución.
  static void setApiBaseUrl(String newUrl) {
    var url = newUrl.trim();
    if (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.endsWith('/api')) {
      url = '$url/api';
    }
    _customApiBaseUrl = url;
  }

  /// Tiempo máximo de espera para cada petición HTTP.
  static const Duration requestTimeout = Duration(seconds: 12);

  /// Intervalo de actualización automática (tiempo real).
  static const Duration refreshInterval = Duration(seconds: 3);

  /// Plantilla de teselas (tiles) de OpenStreetMap.
  static const String tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Atribución requerida por OpenStreetMap.
  static const String tileAttribution = '&copy; OpenStreetMap contributors';

  /// Nombre del paquete usado como User-Agent para el mapa.
  static const String tileUserAgent = 'com.example.gps_tracker';
}
