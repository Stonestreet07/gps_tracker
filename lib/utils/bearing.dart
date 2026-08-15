/// Utilidades para el cálculo de orientación / rumbo (bearing) en el mapa.
library;

import 'dart:math' as math;

/// Calcula el rumbo (bearing) en grados (0° a 360°) que va desde el punto
/// anterior hacia el punto nuevo, usando la fórmula de la "fórmula del
/// rumbo inicial" (initial bearing) de la circunferencia terrestre.
///
/// - 0°    → Norte
/// - 90°   → Este
/// - 180°  → Sur
/// - 270°  → Oeste
///
/// [lat1], [lon1]: coordenadas del punto anterior (grados decimales).
/// [lat2], [lon2]: coordenadas del punto nuevo (grados decimales).
///
/// Devuelve un valor en el rango [0, 360).
double calcularBearing(
  double lat1,
  double lon1,
  double lat2,
  double lon2,
) {
  // Convertir a radianes.
  final lat1Rad = _gradosARadianes(lat1);
  final lat2Rad = _gradosARadianes(lat2);
  final dLon = _gradosARadianes(lon2 - lon1);

  final y = math.sin(dLon) * math.cos(lat2Rad);
  final x = (math.cos(lat1Rad) * math.sin(lat2Rad)) -
      (math.sin(lat1Rad) * math.cos(lat2Rad) * math.cos(dLon));

  final bearingRad = math.atan2(y, x);

  // Convertir de radianes a grados y normalizar a [0, 360).
  final bearingGrados = (_radianesAGrados(bearingRad) + 360) % 360;

  return bearingGrados;
}

/// Convierte grados decimales a radianes.
double _gradosARadianes(double grados) => grados * (math.pi / 180.0);

/// Convierte radianes a grados decimales.
double _radianesAGrados(double radianes) => radianes * (180.0 / math.pi);
