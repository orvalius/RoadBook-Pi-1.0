/// Biblioteca de recursos: imágenes, audios, íconos, mapas y rutas.
///
/// Port de `core/resource_manager.py`. Todo archivo importado se copia
/// a `resources/<categoría>/` y se guarda como ruta relativa a la raíz
/// del proyecto (ej: "resources/images/curva.jpg"), nunca absoluta.
library;

import 'dart:io';

const List<String> resourceCategories = ['images', 'audio', 'icons', 'maps', 'routes'];

/// (bytes copiados, bytes totales).
typedef CopyProgress = void Function(int copied, int total);

class CopyCancelled implements Exception {}

class ResourceManager {
  ResourceManager(this.resourcesRoot) {
    for (final c in resourceCategories) {
      Directory('$resourcesRoot/$c').createSync(recursive: true);
    }
  }

  /// Carpeta `resources` (absoluta).
  final String resourcesRoot;

  /// Raíz del proyecto: la carpeta que contiene `resources`.
  String get projectRoot => Directory(resourcesRoot).parent.path;

  void _check(String category) {
    if (!resourceCategories.contains(category)) {
      throw ArgumentError('Categoría inválida: $category');
    }
  }

  /// Nombres de archivo de la categoría, en orden alfabético.
  List<String> list(String category) {
    _check(category);
    final dir = Directory('$resourcesRoot/$category');
    final names = [
      for (final e in dir.listSync()) if (e is File) e.uri.pathSegments.last,
    ]..sort();
    return names;
  }

  String toRelative(String category, String filename) {
    _check(category);
    return 'resources/$category/$filename';
  }

  /// Ruta absoluta de una ruta guardada (relativa o absoluta).
  String resolve(String path) =>
      path.startsWith('/') ? path : '$projectRoot/$path';

  String absolute(String category, String filename) {
    _check(category);
    return '$resourcesRoot/$category/$filename';
  }

  /// Copia [source] a la biblioteca y devuelve su ruta relativa.
  ///
  /// Si ya existe un archivo con ese nombre se agrega "_1", "_2"...
  /// Con [progress] la copia se hace por bloques (los mbtiles pueden
  /// pesar varios GB); si el callback lanza [CopyCancelled] o falla la
  /// copia, no queda ningún archivo a medias.
  Future<String> importFile(String source, String category, {CopyProgress? progress}) async {
    _check(category);
    final src = File(source);
    if (!src.existsSync()) throw FileSystemException('No existe el archivo', source);
    final name = src.uri.pathSegments.last;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    var dest = File('$resourcesRoot/$category/$name');
    for (var i = 1; dest.existsSync(); i++) {
      dest = File('$resourcesRoot/$category/${stem}_$i$ext');
    }
    final total = src.lengthSync();
    IOSink? sink;
    try {
      sink = dest.openWrite();
      var copied = 0;
      progress?.call(0, total);
      await for (final chunk in src.openRead()) {
        sink.add(chunk);
        copied += chunk.length;
        progress?.call(copied, total);
      }
      await sink.close();
      sink = null;
    } catch (_) {
      await sink?.close();
      if (dest.existsSync()) dest.deleteSync();
      rethrow;
    }
    return toRelative(category, dest.uri.pathSegments.last);
  }

  void delete(String category, String filename) {
    final f = File(absolute(category, filename));
    if (!f.existsSync()) throw FileSystemException('No existe', f.path);
    f.deleteSync();
  }
}

/// Tamaño legible: "850 KB", "1.4 GB".
String formatSize(int bytes) {
  var size = bytes.toDouble();
  for (final unit in ['B', 'KB', 'MB', 'GB']) {
    if (size < 1024 || unit == 'GB') {
      return unit == 'B' || unit == 'KB'
          ? '${size.round()} $unit'
          : '${size.toStringAsFixed(1)} $unit';
    }
    size /= 1024;
  }
  return '${size.toStringAsFixed(1)} GB';
}
