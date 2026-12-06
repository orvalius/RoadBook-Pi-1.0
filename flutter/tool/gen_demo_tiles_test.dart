// Genera los tiles de la demo web con el generador de mapas de la 2.0.
// Uso (desde flutter/): flutter test tool/gen_demo_tiles_test.dart
// Salida: build/demo_tiles.bin (todos los tiles en un archivo; ver
// DemoTilePack en lib/demo/web_main.dart).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/terrain.dart';
import 'package:roadbook_pi/demo/demo_route.dart';
import 'package:roadbook_pi/demo/web_main.dart';
import 'package:roadbook_pi/services/map_generator.dart';

void main() {
  testWidgets('tiles de la demo', (tester) async {
    // En los tests Flutter dibuja con una fuente de bloques: cargar la real.
    final loader = FontLoader('DejaVu Sans')
      ..addFont(Future.value(ByteData.sublistView(File('fonts/DejaVuSans.ttf').readAsBytesSync())));
    await tester.runAsync(loader.load);
    final wps = demoWaypoints();
    final route = RouteMap(
      line: [for (final w in wps) (lat: w.latitud, lon: w.longitud)],
      notes: [for (final w in wps) (w.latitud, w.longitud, w.nombre)],
    );
    final tiles = tilesFor(boundsWithMargin(route.line, demoMarginKm), demoMinZoom, demoMaxZoom);
    await tester.runAsync(() async {
      final labels = {for (var z = demoMinZoom; z <= demoMaxZoom; z++) z: placeLabels(route.notes, z)};
      final index = <String, List<int>>{};
      final data = BytesBuilder(copy: false);
      for (final (z, x, y) in tiles) {
        final jpg = await renderTile(route, z, x, y, labels[z]!, quality: 82);
        index['$z/$x/$y'] = [data.length, jpg.length];
        data.add(jpg);
      }
      final header = utf8.encode(jsonEncode(index));
      final out = BytesBuilder()
        ..add((ByteData(4)..setUint32(0, header.length, Endian.little)).buffer.asUint8List())
        ..add(header)
        ..add(data.takeBytes());
      File('build/demo_tiles.bin')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(out.takeBytes());
    });
    // ignore: avoid_print
    print('Tiles generados: ${tiles.length}');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
