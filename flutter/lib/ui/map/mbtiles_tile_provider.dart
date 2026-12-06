/// Tiles del mapa offline leídos directo del archivo .mbtiles (SQLite).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/mbtiles.dart';

/// PNG transparente de 1×1, para las zonas sin cobertura del mapa.
final Uint8List transparentPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class MbtilesTileProvider extends TileProvider {
  MbtilesTileProvider(this.reader);

  final MbtilesReader reader;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final bytes = reader.tile(coordinates.z, coordinates.x, coordinates.y);
    return MemoryImage(bytes ?? transparentPng);
  }
}
