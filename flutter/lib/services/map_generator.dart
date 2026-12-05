/// Genera un mapa offline (.mbtiles) a partir de la ruta: relieve
/// ilustrativo, cuadrícula de coordenadas reales, la ruta y los nombres de
/// las notas. Sirve para tener mapa sin descargar cartografía.
///
/// El relieve se calcula en un isolate (Dart puro); el dibujo de la ruta y
/// los textos usa el motor de Flutter, y los tiles se guardan en JPEG.
library;

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;
import 'package:sqlite3/sqlite3.dart';

import '../core/geo.dart';
import '../core/log.dart';
import '../core/terrain.dart';

final _log = appLogger('generador');

const generatedMapName = 'ruta_generada.mbtiles';
const generatedDescription = 'Mapa generado automáticamente por RoadBook Pi a partir de la ruta. '
    'No es cartografía real: el relieve es ilustrativo; la ruta, las notas '
    'y la cuadrícula sí tienen posición real.';

const _roadCasing = Color.fromARGB(255, 120, 92, 60);
const _roadFill = Color.fromARGB(255, 250, 236, 196);
const _grid = Color.fromARGB(70, 150, 150, 150);
const _label = Color.fromARGB(255, 45, 40, 35);
const _halo = Color.fromARGB(255, 246, 242, 230);

class RouteMap {
  const RouteMap({required this.line, required this.notes});
  final List<LatLon> line;
  final List<(double, double, String)> notes;
}

class PlacedLabel {
  const PlacedLabel(this.lat, this.lon, this.name);
  final double lat, lon;
  final String name;
}

double labelSize(int z) => z < 15 ? 11 : 13;

TextPainter _text(String s, double size, {Paint? foreground}) => TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          fontSize: size,
          fontFamily: 'DejaVu Sans',
          color: foreground == null ? _label : null,
          foreground: foreground,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

/// Elige qué nombres rotular en un zoom sin que se pisen (en píxeles
/// globales, así un nombre que cruza el borde aparece en ambos tiles).
List<PlacedLabel> placeLabels(List<(double, double, String)> notes, int z) {
  final taken = <Rect>[];
  final placed = <PlacedLabel>[];
  for (final (lat, lon, name) in notes) {
    final g = deg2numFractional(lat, lon, z);
    final tp = _text(name, labelSize(z));
    final box = Rect.fromLTWH(g.x * tileSize + 7, g.y * tileSize - 9, tp.width + 2, tp.height + 4);
    tp.dispose();
    if (taken.any((b) => b.overlaps(box))) continue;
    taken.add(box);
    placed.add(PlacedLabel(lat, lon, name));
  }
  return placed;
}

Offset _px(double lat, double lon, int z, int tx, int ty) {
  final g = deg2numFractional(lat, lon, z);
  return Offset((g.x - tx) * tileSize, (g.y - ty) * tileSize);
}

double gridStep(int z) => z <= 12 ? 0.05 : (z <= 14 ? 0.02 : 0.01);

Future<ui.Image> _rgbaToImage(Uint8List rgba) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final desc = ui.ImageDescriptor.raw(buffer,
      width: tileSize, height: tileSize, pixelFormat: ui.PixelFormat.rgba8888);
  final codec = await desc.instantiateCodec();
  final frame = await codec.getNextFrame();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return frame.image;
}

/// Dibuja el tile completo y lo devuelve como JPEG.
Future<Uint8List> renderTile(RouteMap route, int z, int tx, int ty, List<PlacedLabel> labels,
    {int quality = 88}) async {
  final terrain = await Isolate.run(() => terrainRgba(z, tx, ty));
  final base = await _rgbaToImage(terrain);
  final rec = ui.PictureRecorder();
  final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, 256, 256));
  canvas.drawImage(base, Offset.zero, Paint());
  base.dispose();

  // Cuadrícula de coordenadas reales.
  final step = gridStep(z);
  final nw = num2deg(tx.toDouble(), ty.toDouble(), z), se = num2deg(tx + 1.0, ty + 1.0, z);
  final gridPaint = Paint()
    ..color = _grid
    ..strokeWidth = 1;
  for (var lon = (nw.lon / step).floor() * step; lon <= se.lon; lon += step) {
    final x = _px(nw.lat, lon, z, tx, ty).dx;
    canvas.drawLine(Offset(x, 0), Offset(x, 256), gridPaint);
  }
  for (var lat = (se.lat / step).floor() * step; lat <= nw.lat; lat += step) {
    final y = _px(lat, nw.lon, z, tx, ty).dy;
    canvas.drawLine(Offset(0, y), Offset(256, y), gridPaint);
  }

  // Ruta: borde oscuro y relleno claro, como un camino de tierra.
  if (route.line.length >= 2) {
    final path = Path();
    for (final (i, p) in route.line.indexed) {
      final o = _px(p.lat, p.lon, z, tx, ty);
      if (i == 0) {
        path.moveTo(o.dx, o.dy);
      } else {
        path.lineTo(o.dx, o.dy);
      }
    }
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(path, stroke(_roadCasing, math.max(3, z - 8).toDouble()));
    canvas.drawPath(path, stroke(_roadFill, math.max(1, z - 11).toDouble()));
  }

  if (z >= 13) {
    for (final (lat, lon, _) in route.notes) {
      final o = _px(lat, lon, z, tx, ty);
      if (o.dx > -6 && o.dx < 262 && o.dy > -6 && o.dy < 262) {
        canvas.drawCircle(o, 3, Paint()..color = _roadCasing);
      }
    }
    for (final l in labels) {
      final o = _px(l.lat, l.lon, z, tx, ty);
      if (o.dx > -300 && o.dx < 276 && o.dy > -30 && o.dy < 286) {
        final at = Offset(o.dx + 7, o.dy - 9);
        final halo = _text(
            l.name,
            labelSize(z),
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..color = _halo);
        halo.paint(canvas, at);
        halo.dispose();
        final fill = _text(l.name, labelSize(z));
        fill.paint(canvas, at);
        fill.dispose();
      }
    }
  }

  final picture = rec.endRecording();
  final image = await picture.toImage(256, 256);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  final out = img.Image.fromBytes(
    width: 256,
    height: 256,
    bytes: data!.buffer,
    numChannels: 4,
  );
  return img.encodeJpg(out, quality: quality);
}

typedef GenerateProgress = void Function(int done, int total);

/// Genera el .mbtiles completo en [output] (se reemplaza si existe).
Future<String> generateMbtiles(
  String output,
  RouteMap route, {
  int minZoom = 11,
  int maxZoom = 15,
  double marginKm = 3,
  String name = 'Mapa de la ruta (generado)',
  int quality = 88,
  GenerateProgress? progress,
  bool Function()? cancelled,
}) async {
  final points = route.line.isNotEmpty ? route.line : [for (final (lat, lon, _) in route.notes) (lat: lat, lon: lon)];
  if (points.isEmpty) throw ArgumentError('La ruta no tiene puntos para generar el mapa');
  final partial = File('$output.part');
  File(output).parent.createSync(recursive: true);
  if (partial.existsSync()) partial.deleteSync();

  final bounds = boundsWithMargin(points, marginKm);
  final tiles = tilesFor(bounds, minZoom, maxZoom);
  _log.info('Generando ${tiles.length} tiles (z$minZoom-$maxZoom) en $output');
  final db = sqlite3.open(partial.path);
  try {
    db.execute('CREATE TABLE metadata (name TEXT, value TEXT);'
        'CREATE TABLE tiles (zoom_level INTEGER, tile_column INTEGER, tile_row INTEGER, tile_data BLOB);');
    final (west, south, east, north) = bounds;
    final meta = db.prepare('INSERT INTO metadata VALUES (?, ?)');
    for (final kv in [
      ('name', name),
      ('format', 'jpg'),
      ('type', 'baselayer'),
      ('version', '1'),
      ('description', generatedDescription),
      ('minzoom', '$minZoom'),
      ('maxzoom', '$maxZoom'),
      ('bounds', [west, south, east, north].map((v) => v.toStringAsFixed(6)).join(',')),
      ('center', '${((west + east) / 2).toStringAsFixed(6)},${((south + north) / 2).toStringAsFixed(6)},${maxZoom - 1}'),
    ]) {
      meta.execute([kv.$1, kv.$2]);
    }
    meta.close();
    final labels = {for (var z = minZoom; z <= maxZoom; z++) z: placeLabels(route.notes, z)};
    final insert = db.prepare('INSERT INTO tiles VALUES (?, ?, ?, ?)');
    db.execute('BEGIN');
    for (final (i, (z, x, y)) in tiles.indexed) {
      if (cancelled?.call() ?? false) throw const _Cancelled();
      final jpg = await renderTile(route, z, x, y, labels[z]!, quality: quality);
      insert.execute([z, x, (1 << z) - 1 - y, jpg]);
      progress?.call(i + 1, tiles.length);
    }
    db.execute('COMMIT');
    insert.close();
    db.execute('CREATE UNIQUE INDEX tile_index ON tiles (zoom_level, tile_column, tile_row)');
    db.close();
  } catch (_) {
    db.close();
    if (partial.existsSync()) partial.deleteSync();
    rethrow;
  }
  partial.renameSync(output);
  _log.info('Mapa generado: $output');
  return output;
}

class _Cancelled implements Exception {
  const _Cancelled();
}

/// ¿Se canceló la generación?
bool isGenerationCancelled(Object e) => e is _Cancelled;
