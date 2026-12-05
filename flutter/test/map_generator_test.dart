import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/geo.dart';
import 'package:roadbook_pi/core/mbtiles.dart';
import 'package:roadbook_pi/core/terrain.dart';
import 'package:roadbook_pi/services/map_generator.dart';

void main() {
  test('hash idéntico al de la 1.x (numpy)', () {
    expect(hash01(0, 0, 7), closeTo(0.8832277655601501, 1e-12));
    expect(hash01(1, 7, 7), closeTo(0.01025480031967163, 1e-12));
    expect(hash01(-5, 3, 7), closeTo(0.08746600151062012, 1e-12));
    expect(hash01(123456, -99, 7), closeTo(0.617427408695221, 1e-12));
  });

  test('terreno igual al de la 1.x, píxel a píxel (±1)', () {
    // Valores de core/map_generator.py para Córdoba (-31.42, -64.18).
    const ref = {
      (11, 658, 1212): [[226, 215, 186], [243, 235, 209], [238, 239, 203], [214, 199, 161]],
      (13, 2635, 4849): [[196, 188, 164], [205, 199, 158], [231, 223, 199], [232, 234, 203]],
      (15, 10542, 19399): [[189, 204, 154], [195, 196, 155], [211, 213, 173], [178, 189, 147]],
    };
    const pixels = [(0, 0), (100, 37), (255, 255), (128, 200)];
    for (final MapEntry(key: (z, x, y), value: colors) in ref.entries) {
      expect(deg2num(-31.42, -64.18, z), (x: x, y: y));
      final rgba = terrainRgba(z, x, y);
      for (final (i, (r, c)) in pixels.indexed) {
        final o = (r * 256 + c) * 4;
        for (var k = 0; k < 3; k++) {
          expect(rgba[o + k], inInclusiveRange(colors[i][k] - 1, colors[i][k] + 1), reason: 'z$z ($r,$c) canal $k');
        }
        expect(rgba[o + 3], 255);
      }
    }
  });

  test('cobertura: margen y cantidad de tiles como la 1.x', () {
    final b = boundsWithMargin([(lat: -31.4, lon: -64.2), (lat: -31.5, lon: -64.1)], 3);
    expect(b.$1, closeTo(-64.23159004542194, 1e-9));
    expect(b.$2, closeTo(-31.526949335249732, 1e-9));
    expect(b.$3, closeTo(-64.06840995457806, 1e-9));
    expect(b.$4, closeTo(-31.373050664750266, 1e-9));
    expect(tilesFor(b, 11, 15), hasLength(391));
  });

  testWidgets('genera un .mbtiles JPEG que la app puede abrir', (tester) async {
    final dir = Directory.systemTemp.createTempSync('rb_gen');
    final out = '${dir.path}/maps/ruta_generada.mbtiles';
    const route = RouteMap(
      line: [(lat: -31.40, lon: -64.20), (lat: -31.41, lon: -64.19), (lat: -31.42, lon: -64.18)],
      notes: [(-31.40, -64.20, 'Largada'), (-31.42, -64.18, 'Cabalén')],
    );
    final calls = <int>[];
    await tester.runAsync(() => generateMbtiles(out, route,
        minZoom: 12, maxZoom: 13, marginKm: 0.5, progress: (d, t) => calls.add(t)));
    expect(File('$out.part').existsSync(), isFalse);
    final info = inspectMbtiles(out);
    expect(info.format, 'jpg');
    expect((info.minZoom, info.maxZoom), (12, 13));
    final total = tilesFor(boundsWithMargin(route.line, 0.5), 12, 13).length;
    expect(calls, hasLength(total));
    final reader = MbtilesReader.open(out)!;
    final t = deg2num(-31.41, -64.19, 13);
    final jpg = reader.tile(13, t.x, t.y)!;
    expect(jpg.sublist(0, 2), [0xFF, 0xD8]);
    reader.close();
    dir.deleteSync(recursive: true);
  });

  testWidgets('cancelar no deja archivos', (tester) async {
    final dir = Directory.systemTemp.createTempSync('rb_gen');
    final out = '${dir.path}/m.mbtiles';
    Object? error;
    await tester.runAsync(() async {
      try {
        await generateMbtiles(out, const RouteMap(line: [(lat: 0, lon: 0)], notes: []),
            minZoom: 12, maxZoom: 12, cancelled: () => true);
      } catch (e) {
        error = e;
      }
    });
    expect(isGenerationCancelled(error!), isTrue);
    expect(dir.listSync(), isEmpty);
    dir.deleteSync(recursive: true);
  });
}
