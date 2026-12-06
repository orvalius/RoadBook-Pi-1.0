/// Lectura e inspección de mapas offline MBTiles.
///
/// Port de `core/map_manager.py`. Los archivos se abren en solo
/// lectura (en la SD de la Pi no crea archivos de journal).
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

class InvalidMbtilesException implements Exception {
  InvalidMbtilesException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Resumen de un MBTiles para mostrar antes de usarlo.
class MbtilesInfo {
  const MbtilesInfo({
    required this.path,
    required this.name,
    required this.format,
    required this.minZoom,
    required this.maxZoom,
    required this.bounds,
    required this.sizeBytes,
    this.description,
  });

  final String path;
  final String name;
  final String format;
  final int? minZoom;
  final int? maxZoom;

  /// (oeste, sur, este, norte).
  final (double, double, double, double)? bounds;
  final int sizeBytes;
  final String? description;

  /// Tiles vectoriales: el visor de RoadBook dibuja solo raster.
  bool get isVector => format.toLowerCase() == 'pbf' || format.toLowerCase() == 'mvt';

  int clampZoom(int zoom) {
    if (minZoom == null || maxZoom == null) return zoom;
    return zoom.clamp(minZoom!, maxZoom!);
  }
}

(double, double, double, double)? _parseBounds(String? raw) {
  if (raw == null) return null;
  final parts = raw.split(',').map((s) => double.tryParse(s.trim())).toList();
  if (parts.length != 4 || parts.contains(null)) return null;
  return (parts[0]!, parts[1]!, parts[2]!, parts[3]!);
}

/// Valida un MBTiles y devuelve su resumen.
MbtilesInfo inspectMbtiles(String path) {
  final file = File(path);
  final name = file.uri.pathSegments.isEmpty ? path : file.uri.pathSegments.last;
  if (!file.existsSync()) throw InvalidMbtilesException('No existe el archivo: $path');
  final Database db;
  try {
    db = sqlite3.open(path, mode: OpenMode.readOnly);
  } on SqliteException catch (e) {
    throw InvalidMbtilesException('No se pudo abrir $name: ${e.message}');
  }
  try {
    final Set<String> objects;
    try {
      objects = {
        for (final r in db.select("SELECT name FROM sqlite_master WHERE type IN ('table', 'view')"))
          r['name'] as String,
      };
    } on SqliteException catch (e) {
      throw InvalidMbtilesException('$name no es una base SQLite válida (${e.message})');
    }
    if (!objects.contains('tiles')) {
      throw InvalidMbtilesException("$name no es un MBTiles (no tiene la tabla 'tiles')");
    }
    final meta = <String, String>{};
    if (objects.contains('metadata')) {
      for (final r in db.select('SELECT name, value FROM metadata')) {
        meta[r['name'] as String] = '${r['value']}';
      }
    }
    int? minZ = int.tryParse(meta['minzoom'] ?? '');
    int? maxZ = int.tryParse(meta['maxzoom'] ?? '');
    if (minZ == null || maxZ == null) {
      final r = db.select('SELECT MIN(zoom_level) AS a, MAX(zoom_level) AS b FROM tiles').first;
      minZ = r['a'] as int?;
      maxZ = r['b'] as int?;
    }
    final stem = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
    return MbtilesInfo(
      path: path,
      name: (meta['name']?.isNotEmpty ?? false) ? meta['name']! : stem,
      format: meta['format'] ?? 'png',
      minZoom: minZ,
      maxZoom: maxZ,
      bounds: _parseBounds(meta['bounds']),
      sizeBytes: file.lengthSync(),
      description: meta['description'],
    );
  } finally {
    db.close();
  }
}

/// Lector de tiles de un MBTiles (esquema XYZ hacia afuera).
class MbtilesReader {
  MbtilesReader._(this.path, this._db);

  /// Abre el archivo o devuelve null si no existe / no se puede abrir.
  static MbtilesReader? open(String? path) {
    if (path == null || !File(path).existsSync()) return null;
    try {
      return MbtilesReader._(path, sqlite3.open(path, mode: OpenMode.readOnly));
    } on SqliteException {
      return null;
    }
  }

  final String path;
  final Database _db;
  PreparedStatement? _stmt;

  /// Bytes del tile XYZ (z, x, y), o null si no existe.
  Uint8List? tile(int z, int x, int y) {
    final tmsY = (1 << z) - 1 - y;
    _stmt ??= _db.prepare(
        'SELECT tile_data FROM tiles WHERE zoom_level = ? AND tile_column = ? AND tile_row = ?');
    final rows = _stmt!.select([z, x, tmsY]);
    if (rows.isEmpty) return null;
    final data = rows.first['tile_data'];
    return data is Uint8List ? data : (data is List<int> ? Uint8List.fromList(data) : null);
  }

  void close() {
    _stmt?.close();
    _db.close();
  }
}
