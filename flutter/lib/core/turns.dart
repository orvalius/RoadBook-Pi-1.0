/// Cálculo de giros de la ruta: para qué lado dobla y en qué ángulo.
///
/// Port de `core/turns.py` (1.3). Con un track GPX se mide sobre la
/// curva real del camino; sin él, entre los tramos rectos que unen las
/// notas. Lógica pura.
library;

import 'geo.dart';

/// Por debajo de este cambio de rumbo se considera que sigue recto.
const double straightThresholdDeg = 15;

/// Tramos más cortos se ignoran (notas casi superpuestas).
const double minLegM = 15;

/// Distancia sobre el track, antes y después del punto, para medir rumbos.
const double trackLookaroundM = 120;

/// Escala de severidad (límite superior inclusive, nombre).
const List<(double, String)> severityScale = [
  (45, 'suave'),
  (90, 'media'),
  (135, 'cerrada'),
  (180, 'horquilla'),
];

/// Giro en una nota de la ruta.
class Turn {
  const Turn({required this.angulo, required this.rumboSalida});

  /// Cambio de rumbo con signo (-180 a 180). Positivo = derecha.
  final double angulo;

  /// Rumbo absoluto después del giro (0 = norte).
  final double rumboSalida;

  /// Magnitud redondeada a 5°, como en un libro de ruta.
  int get grados => (angulo.abs() / 5).round() * 5;

  /// "izquierda", "derecha" o "recto".
  String get lado {
    if (angulo.abs() < straightThresholdDeg) return 'recto';
    return angulo > 0 ? 'derecha' : 'izquierda';
  }

  /// Suave, media, cerrada u horquilla ("" si es recto). Usa [grados]
  /// para que el cartel nunca diga "45°" y "media" a la vez.
  String get severidad {
    if (lado == 'recto') return '';
    for (final (limit, name) in severityScale) {
      if (grados <= limit) return name;
    }
    return severityScale.last.$2;
  }

  /// Texto corto para el cartel: "Derecha 45°", "Recto".
  String get texto {
    if (lado == 'recto') return 'Recto';
    return '${lado[0].toUpperCase()}${lado.substring(1)} $grados°';
  }
}

LatLon? _previousDistinct(List<LatLon> points, int i) {
  for (var j = i - 1; j >= 0; j--) {
    if (distanceBetween(points[j], points[i]) >= minLegM) return points[j];
  }
  return null;
}

LatLon? _nextDistinct(List<LatLon> points, int i) {
  for (var j = i + 1; j < points.length; j++) {
    if (distanceBetween(points[i], points[j]) >= minLegM) return points[j];
  }
  return null;
}

int nearestIndex(List<LatLon> track, LatLon point) {
  var best = 0;
  var bestDistance = double.infinity;
  for (var k = 0; k < track.length; k++) {
    final d = distanceBetween(track[k], point);
    if (d < bestDistance) {
      bestDistance = d;
      best = k;
    }
  }
  return best;
}

LatLon? _walk(List<LatLon> track, int start, int step, double meters) {
  var walked = 0.0;
  var k = start;
  while (k + step >= 0 && k + step < track.length) {
    walked += distanceBetween(track[k], track[k + step]);
    k += step;
    if (walked >= meters) return track[k];
  }
  return k != start && walked >= minLegM ? track[k] : null;
}

Turn? _turnFrom(LatLon? before, LatLon at, LatLon? after) {
  if (before == null || after == null) return null;
  final bIn = bearingDeg(before, at);
  final bOut = bearingDeg(at, after);
  return Turn(angulo: signedTurnDeg(bIn, bOut), rumboSalida: bOut);
}

/// Calcula el giro en cada punto de la ruta.
///
/// Devuelve null en la largada, la llegada y donde no hay tramos de
/// largo suficiente alrededor.
List<Turn?> computeTurns(List<LatLon> points, [List<LatLon>? track]) {
  final useTrack = track != null && track.length >= 3;
  final turns = <Turn?>[];
  for (var i = 0; i < points.length; i++) {
    if (i == 0 || i == points.length - 1) {
      turns.add(null);
      continue;
    }
    Turn? turn;
    if (useTrack) {
      final k = nearestIndex(track, points[i]);
      turn = _turnFrom(
        _walk(track, k, -1, trackLookaroundM),
        track[k],
        _walk(track, k, 1, trackLookaroundM),
      );
    }
    turn ??= _turnFrom(
      _previousDistinct(points, i),
      points[i],
      _nextDistinct(points, i),
    );
    turns.add(turn);
  }
  return turns;
}
