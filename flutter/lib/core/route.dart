/// Ruta: lectura de GPX y orden de las notas.
///
/// Port de `core/route.py`. Lee puntos de track (`trkpt`) o, si el
/// archivo no tiene track, de ruta (`rtept`), ignorando el namespace.
library;

import 'dart:io';

import 'package:xml/xml.dart';

import 'geo.dart';
import 'log.dart';
import 'models.dart';
import 'turns.dart' show nearestIndex;

final _log = appLogger('route');

/// Puntos (lat, lon) de un GPX, en orden. Vacío si no se puede leer.
List<LatLon> parseGpx(String path) {
  final file = File(path);
  if (!file.existsSync()) {
    _log.warning('No se encontró el archivo GPX en $path');
    return [];
  }
  return parseGpxString(file.readAsStringSync(), source: path);
}

/// Igual que [parseGpx] pero sobre el contenido del archivo.
List<LatLon> parseGpxString(String content, {String source = 'GPX'}) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(content);
  } on XmlException catch (e) {
    _log.severe('Error parseando $source: $e');
    return [];
  }
  final byTag = <String, List<LatLon>>{'trkpt': [], 'rtept': []};
  for (final el in doc.descendants.whereType<XmlElement>()) {
    final tag = el.name.local;
    if (!byTag.containsKey(tag)) continue;
    final lat = double.tryParse(el.getAttribute('lat') ?? '');
    final lon = double.tryParse(el.getAttribute('lon') ?? '');
    if (lat == null || lon == null) continue;
    byTag[tag]!.add((lat: lat, lon: lon));
  }
  final points = byTag['trkpt']!.isNotEmpty ? byTag['trkpt']! : byTag['rtept']!;
  _log.info('${points.length} puntos leídos desde $source');
  return points;
}

class InvalidGpxException implements Exception {
  InvalidGpxException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Resumen de un GPX para mostrar antes de usarlo.
class GpxInfo {
  const GpxInfo(this.path, this.pointCount, this.lengthM);
  final String path;
  final int pointCount;
  final double lengthM;
}

/// Valida un GPX y devuelve su resumen.
GpxInfo inspectGpx(String path) {
  final name = path.split(Platform.pathSeparator).last;
  if (!File(path).existsSync()) {
    throw InvalidGpxException('No existe el archivo: $path');
  }
  final track = parseGpx(path);
  if (track.isEmpty) {
    throw InvalidGpxException(
        '$name no tiene puntos de track ni de ruta (¿es un GPX válido?)');
  }
  return GpxInfo(path, track.length, pathLengthM(track));
}

/// Ordena los waypoints según su posición a lo largo del track.
List<Waypoint> orderWaypointsByTrack(
    List<Waypoint> waypoints, List<LatLon> track) {
  if (track.isEmpty) return List.of(waypoints);
  final indexed = [
    for (final (i, wp) in waypoints.indexed)
      (i, wp, nearestIndex(track, (lat: wp.latitud, lon: wp.longitud))),
  ];
  // Orden estable: a igual índice de track, se respeta el orden original.
  indexed.sort((a, b) {
    final c = a.$3.compareTo(b.$3);
    return c != 0 ? c : a.$1.compareTo(b.$1);
  });
  return [for (final (_, wp, _) in indexed) wp];
}

/// Orden sin GPX: `orden_ruta` manual y, como último recurso, el id.
List<Waypoint> orderWaypointsFallback(List<Waypoint> waypoints) {
  final sorted = List.of(waypoints);
  sorted.sort((a, b) {
    final oa = a.ordenRuta?.toDouble() ?? double.infinity;
    final ob = b.ordenRuta?.toDouble() ?? double.infinity;
    final c = oa.compareTo(ob);
    return c != 0 ? c : (a.id ?? 0).compareTo(b.id ?? 0);
  });
  return sorted;
}

/// Orden final de la ruta y track usado (vacío si no hay GPX válido).
(List<Waypoint>, List<LatLon>) resolveRoute(
    List<Waypoint> waypoints, String? gpxPath) {
  if (gpxPath != null && gpxPath.isNotEmpty) {
    final track = parseGpx(gpxPath);
    if (track.isNotEmpty) return (orderWaypointsByTrack(waypoints, track), track);
    _log.warning('gpx_path ($gpxPath) sin puntos válidos: orden por notas');
  }
  return (orderWaypointsFallback(waypoints), const []);
}
