/// Cálculos geográficos: distancias, rumbos y proyección Web Mercator.
///
/// Port de las funciones equivalentes de la versión 1.x
/// (`NavigationEngine.haversine_distance`, `core/turns.py`,
/// `core/map_manager.py`). Lógica pura, sin Flutter.
library;

import 'dart:math' as math;

/// Par (latitud, longitud) en grados decimales.
typedef LatLon = ({double lat, double lon});

const double earthRadiusM = 6371000;

double _rad(double deg) => deg * math.pi / 180;
double _deg(double rad) => rad * 180 / math.pi;

/// Distancia en metros entre dos coordenadas (fórmula de haversine).
double haversineDistance(double lat1, double lon1, double lat2, double lon2) {
  final phi1 = _rad(lat1), phi2 = _rad(lat2);
  final dPhi = _rad(lat2 - lat1), dLambda = _rad(lon2 - lon1);
  final a = math.pow(math.sin(dPhi / 2), 2) +
      math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLambda / 2), 2);
  return earthRadiusM * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

/// Distancia en metros entre dos [LatLon].
double distanceBetween(LatLon a, LatLon b) =>
    haversineDistance(a.lat, a.lon, b.lat, b.lon);

/// Rumbo inicial de [a] hacia [b] en grados (0 = norte, 90 = este).
double bearingDeg(LatLon a, LatLon b) {
  final lat1 = _rad(a.lat), lat2 = _rad(b.lat);
  final dLon = _rad(b.lon - a.lon);
  final x = math.sin(dLon) * math.cos(lat2);
  final y = math.cos(lat1) * math.sin(lat2) -
      math.sin(lat1) * math.cos(lat2) * math.cos(dLon);
  return (_deg(math.atan2(x, y)) + 360) % 360;
}

/// Cambio de rumbo con signo en (-180, 180]: positivo = derecha.
double signedTurnDeg(double bearingIn, double bearingOut) {
  final delta = (bearingOut - bearingIn + 180) % 360 - 180;
  return delta == -180 ? 180 : delta;
}

/// Diferencia angular absoluta entre dos rumbos, en [0, 180].
double angularDifference(double a, double b) {
  final diff = (a - b).abs() % 360;
  return diff <= 180 ? diff : 360 - diff;
}

/// Largo de un recorrido en metros (suma de tramos en línea recta).
double pathLengthM(List<LatLon> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    total += distanceBetween(points[i - 1], points[i]);
  }
  return total;
}

/// Coordenada -> tile XYZ fraccionario (Web Mercator).
({double x, double y}) deg2numFractional(double lat, double lon, int zoom) {
  final n = math.pow(2, zoom).toDouble();
  final latRad = _rad(lat);
  final x = (lon + 180) / 360 * n;
  final y = (1 - math.log(math.tan(latRad) + 1 / math.cos(latRad)) / math.pi) /
      2 *
      n;
  return (x: x, y: y);
}

/// Coordenada -> tile XYZ entero que la contiene.
({int x, int y}) deg2num(double lat, double lon, int zoom) {
  final f = deg2numFractional(lat, lon, zoom);
  return (x: f.x.floor(), y: f.y.floor());
}

/// Esquina noroeste de un tile XYZ (admite valores fraccionarios).
LatLon num2deg(double x, double y, int zoom) {
  final n = math.pow(2, zoom).toDouble();
  final lon = x / n * 360 - 180;
  final latRad = math.atan(_sinh(math.pi * (1 - 2 * y / n)));
  return (lat: _deg(latRad), lon: lon);
}

double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
