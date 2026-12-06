/// Detección de entrada al radio de los waypoints.
///
/// Port de `core/navigation_engine.py`: transición afuera->adentro con
/// histéresis por estado, condiciones de velocidad/rumbo y
/// waypoints no re-disparables.
library;

import 'geo.dart';
import 'log.dart';
import 'models.dart';

final _log = appLogger('navegacion');

const double defaultHeadingToleranceDeg = 45;

class NavigationEngine {
  NavigationEngine({this.headingToleranceDeg = defaultHeadingToleranceDeg});

  final double headingToleranceDeg;

  /// Se llama cada vez que se entra al radio de un waypoint (y se
  /// cumplen sus condiciones).
  void Function(Waypoint)? onWaypointReached;

  List<Waypoint> _waypoints = [];
  final Map<int, bool> _inside = {};
  final Set<int> _alreadyFired = {};

  List<Waypoint> get waypoints => List.unmodifiable(_waypoints);

  void loadWaypoints(List<Waypoint> waypoints) {
    _waypoints = [for (final w in waypoints) if (w.activo) w];
    final valid = {for (final w in _waypoints) if (w.id != null) w.id!};
    _inside.removeWhere((id, _) => !valid.contains(id));
    for (final id in valid) {
      _inside.putIfAbsent(id, () => false);
    }
  }

  void updatePosition(GpsPosition position) {
    if (!position.hasFix) return;
    for (final wp in List.of(_waypoints)) {
      final id = wp.id;
      if (id == null) continue;
      // Descarte rápido: si la latitud ya está fuera del radio, no hay
      // que calcular haversine.
      final latDiffM = (position.latitude - wp.latitud).abs() * 111320;
      final isInside = latDiffM <= wp.radio &&
          haversineDistance(position.latitude, position.longitude, wp.latitud,
                  wp.longitud) <=
              wp.radio;
      final wasInside = _inside[id] ?? false;
      _inside[id] = isInside;
      if (isInside && !wasInside) _handleEntry(wp, position);
    }
  }

  bool _conditionsMet(Waypoint wp, GpsPosition p) {
    if (wp.velocidad != null && p.speed < wp.velocidad!) return false;
    if (wp.angulo != null) {
      if (p.heading == null) return false;
      if (angularDifference(p.heading!, wp.angulo!) > headingToleranceDeg) {
        return false;
      }
    }
    return true;
  }

  void _handleEntry(Waypoint wp, GpsPosition p) {
    if (!_conditionsMet(wp, p)) return;
    if (!wp.reTriggerable && _alreadyFired.contains(wp.id)) return;
    _alreadyFired.add(wp.id!);
    _log.info('Waypoint alcanzado: id=${wp.id} nombre=${wp.nombre}');
    onWaypointReached?.call(wp);
  }

  /// Waypoint más cercano y su distancia, o null si no hay.
  (Waypoint, double)? nearest(GpsPosition p) {
    (Waypoint, double)? best;
    for (final wp in _waypoints) {
      final d = haversineDistance(p.latitude, p.longitude, wp.latitud, wp.longitud);
      if (best == null || d < best.$2) best = (wp, d);
    }
    return best;
  }
}
