/// Roadbook Rendering Engine: secuencia de notas y avance en vivo.
///
/// Port de `core/roadbook_engine.py`.
library;

import 'geo.dart';
import 'models.dart';
import 'turns.dart';

/// Una nota de la tira del roadbook.
class RoadbookEntry {
  const RoadbookEntry({
    required this.waypoint,
    required this.orden,
    required this.distanciaParcialM,
    required this.distanciaTotalM,
    this.giro,
  });

  final Waypoint waypoint;
  final int orden;

  /// Distancia desde la nota anterior.
  final double distanciaParcialM;

  /// Distancia acumulada desde el inicio de la ruta.
  final double distanciaTotalM;

  /// Giro en esta nota (null en largada, llegada o sin geometría).
  final Turn? giro;

  /// "largada" para la primera nota sin giro, "llegada" para el resto.
  String get endKind => orden == 0 ? 'largada' : 'llegada';
}

/// Estado de la tira en una posición dada.
class RoadbookState {
  const RoadbookState({
    required this.entries,
    required this.currentIndex,
    required this.distanceToNextM,
    required this.progressFraction,
    required this.distanceTraveledM,
  });

  final List<RoadbookEntry> entries;

  /// Índice de la próxima nota a alcanzar.
  final int currentIndex;
  final double? distanceToNextM;

  /// Avance dentro del tramo actual (0 a 1).
  final double progressFraction;
  final double distanceTraveledM;
}

/// Arma las notas de la ruta con distancias y giros.
List<RoadbookEntry> buildEntries(List<Waypoint> ordered,
    [List<LatLon>? track]) {
  final turns =
      computeTurns([for (final w in ordered) (lat: w.latitud, lon: w.longitud)], track);
  final entries = <RoadbookEntry>[];
  var total = 0.0;
  Waypoint? previous;
  for (final (i, wp) in ordered.indexed) {
    final parcial = previous == null
        ? 0.0
        : haversineDistance(
            previous.latitud, previous.longitud, wp.latitud, wp.longitud);
    total += parcial;
    entries.add(RoadbookEntry(
      waypoint: wp,
      orden: i,
      distanciaParcialM: parcial,
      distanciaTotalM: total,
      giro: turns[i],
    ));
    previous = wp;
  }
  return entries;
}

class RoadbookEngine {
  RoadbookEngine(this.entries);

  final List<RoadbookEntry> entries;
  int _current = 0;

  int get currentIndex => _current;

  /// Avanza la tira según la posición y devuelve el estado.
  RoadbookState updatePosition(GpsPosition position) {
    if (entries.isEmpty) {
      return const RoadbookState(
        entries: [],
        currentIndex: 0,
        distanceToNextM: null,
        progressFraction: 0,
        distanceTraveledM: 0,
      );
    }
    if (!position.hasFix) return _snapshot(null);
    while (_current < entries.length - 1) {
      final wp = entries[_current].waypoint;
      final d = haversineDistance(
          position.latitude, position.longitude, wp.latitud, wp.longitud);
      if (d <= wp.radio) {
        _current++;
      } else {
        break;
      }
    }
    return _snapshot(position);
  }

  RoadbookState _snapshot(GpsPosition? position) {
    final entry = entries[_current];
    double? toNext;
    var progress = 0.0;
    if (position != null) {
      toNext = haversineDistance(position.latitude, position.longitude,
          entry.waypoint.latitud, entry.waypoint.longitud);
      final segment = entry.distanciaParcialM;
      progress = segment > 0 ? (1 - toNext / segment).clamp(0.0, 1.0) : 1.0;
    }
    final traveledBefore = _current > 0 ? entries[_current - 1].distanciaTotalM : 0.0;
    final within = toNext != null && entry.distanciaParcialM > 0
        ? entry.distanciaParcialM - toNext
        : 0.0;
    return RoadbookState(
      entries: entries,
      currentIndex: _current,
      distanceToNextM: toNext,
      progressFraction: progress,
      distanceTraveledM: (traveledBefore + within) < 0 ? 0 : traveledBefore + within,
    );
  }

  void reset() => _current = 0;
}
