import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/config.dart';
import 'package:roadbook_pi/core/mbtiles.dart';
import 'package:roadbook_pi/core/models.dart';
import 'package:roadbook_pi/core/resources.dart';
import 'package:roadbook_pi/core/route.dart';
import 'package:roadbook_pi/data/database.dart';
import 'package:roadbook_pi/data/repositories.dart';

const gpxTrack = '''<?xml version="1.0"?>
<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">
  <trk><trkseg>
    <trkpt lat="-31.60" lon="-64.30"/><trkpt lat="-31.50" lon="-64.35"/><trkpt lat="-31.40" lon="-64.40"/>
  </trkseg></trk>
</gpx>''';

const gpxRouteOnly = '''<gpx xmlns="http://www.topografix.com/GPX/1/1">
  <rte><rtept lat="-31.40" lon="-64.40"/><rtept lat="-31.60" lon="-64.30"/></rte>
</gpx>''';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('rb_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('base de datos', () {
    test('base nueva: aplica las 3 migraciones de la 1.x', () {
      final db = AppDatabase.open('${tmp.path}/nueva.db');
      expect(db.appliedVersions(), {1, 2, 3});
      expect(db.applyMigrations(), isEmpty);
      db.close();
    });

    test('abre una base real creada por la versión 1.x (Rally de Córdoba)', () {
      final copy = File('test/fixtures/roadbook_v1.db').copySync('${tmp.path}/v1.db');
      final db = AppDatabase.open(copy.path);
      expect(db.applyMigrations(), isEmpty);
      final wps = WaypointRepository(db).listAll();
      expect(wps, hasLength(14));
      final parque = wps.firstWhere((w) => w.id == 1);
      expect(parque.nombre, 'Parque de Servicios - Autódromo Cabalén');
      expect(parque.imagen, 'resources/images/plano_parque_servicios.png');
      expect(wps.firstWhere((w) => w.id == 2).icono, 'largada');
      db.close();
    });

    test('base corrupta: se preserva y se arranca con una nueva', () {
      final path = '${tmp.path}/rota.db';
      File(path).writeAsStringSync('esto no es sqlite' * 100);
      final db = AppDatabase.open(path);
      expect(WaypointRepository(db).listAll(), isEmpty);
      db.close();
      expect(tmp.listSync().map((e) => e.path).any((p) => p.contains('rota.corrupt-')), isTrue);
    });

    test('CRUD de waypoints y orden por prioridad', () {
      final db = AppDatabase.memory();
      final repo = WaypointRepository(db);
      final a = repo.create(Waypoint(nombre: 'B', latitud: 1, longitud: 2, prioridad: 1));
      repo.create(Waypoint(nombre: 'A', latitud: 1, longitud: 2, prioridad: 1, activo: false));
      repo.create(Waypoint(nombre: 'Z', latitud: 1, longitud: 2, prioridad: 5, icono: 'vado', ordenRuta: 3));
      expect(repo.listAll().map((w) => w.nombre), ['Z', 'A', 'B']);
      expect(repo.listAll(onlyActive: true).map((w) => w.nombre), ['Z', 'B']);
      repo.update(a..radio = 80);
      expect(repo.get(a.id!).radio, 80);
      repo.setActive(a.id!, false);
      expect(repo.get(a.id!).activo, isFalse);
      repo.delete(a.id!);
      expect(() => repo.get(a.id!), throwsA(isA<WaypointNotFound>()));
      expect(() => repo.delete(999), throwsA(isA<WaypointNotFound>()));
    });

    test('secuencias de acciones: reemplazo y borrado en cascada', () {
      final db = AppDatabase.memory();
      final wp = WaypointRepository(db).create(Waypoint(nombre: 'X', latitud: 0, longitud: 0));
      final actions = ActionRepository(db);
      actions.replaceSequence(wp.id!, [
        WaypointAction(waypointId: 0, orden: 9, tipo: 'show_image', payload: {'path': 'a.png'}),
        WaypointAction(waypointId: 0, orden: 9, tipo: 'wait', payload: {'seconds': 2.5}),
      ]);
      final list = actions.listForWaypoint(wp.id!);
      expect([for (final a in list) a.orden], [0, 1]);
      expect(list[1].payload['seconds'], 2.5);
      WaypointRepository(db).delete(wp.id!);
      expect(actions.listForWaypoint(wp.id!), isEmpty);
    });
  });

  group('GPX', () {
    String write(String name, String content) =>
        (File('${tmp.path}/$name')..writeAsStringSync(content)).path;

    test('track y fallback a ruta (rtept)', () {
      expect(parseGpx(write('t.gpx', gpxTrack)), hasLength(3));
      final route = parseGpx(write('r.gpx', gpxRouteOnly));
      expect(route.first, (lat: -31.40, lon: -64.40));
    });

    test('prefiere track sobre ruta', () {
      final both = gpxTrack.replaceFirst('</gpx>', '<rte><rtept lat="0" lon="0"/></rte></gpx>');
      expect(parseGpx(write('b.gpx', both)), hasLength(3));
    });

    test('inspección y errores', () {
      final info = inspectGpx(write('t.gpx', gpxTrack));
      expect(info.pointCount, 3);
      expect(info.lengthM, inInclusiveRange(20000, 25000));
      expect(() => inspectGpx('${tmp.path}/nada.gpx'), throwsA(isA<InvalidGpxException>()));
      expect(() => inspectGpx(write('x.gpx', 'no <es xml')), throwsA(isA<InvalidGpxException>()));
      expect(() => inspectGpx(write('w.gpx', '<gpx><wpt lat="1" lon="1"/></gpx>')),
          throwsA(isA<InvalidGpxException>()));
    });

    test('orden por track y fallback por orden_ruta / id', () {
      final wps = [
        Waypoint(id: 1, nombre: 'Norte', latitud: -31.40, longitud: -64.40),
        Waypoint(id: 2, nombre: 'Sur', latitud: -31.60, longitud: -64.30, ordenRuta: 1),
        Waypoint(id: 3, nombre: 'Centro', latitud: -31.50, longitud: -64.35, ordenRuta: 2),
      ];
      final (byTrack, track) = resolveRoute(wps, write('t.gpx', gpxTrack));
      expect(byTrack.map((w) => w.nombre), ['Sur', 'Centro', 'Norte']);
      expect(track, hasLength(3));
      final (fallback, none) = resolveRoute(wps, null);
      expect(fallback.map((w) => w.nombre), ['Sur', 'Centro', 'Norte']);
      expect(none, isEmpty);
    });
  });

  group('MBTiles', () {
    test('inspección de un archivo válido', () {
      final info = inspectMbtiles('test/fixtures/mini.mbtiles');
      expect(info.name, 'Mapa de prueba');
      expect(info.format, 'png');
      expect((info.minZoom, info.maxZoom), (10, 12));
      expect(info.bounds, (-64.6, -31.7, -64.1, -31.2));
      expect(info.isVector, isFalse);
      expect(info.clampZoom(15), 12);
    });

    test('zoom desde los tiles y valores por defecto', () {
      final info = inspectMbtiles('test/fixtures/sin_meta.mbtiles');
      expect((info.minZoom, info.maxZoom), (7, 9));
      expect(info.name, 'sin_meta');
      expect(info.format, 'png');
    });

    test('vectorial y archivos inválidos', () {
      expect(inspectMbtiles('test/fixtures/vector.mbtiles').isVector, isTrue);
      final bad = File('${tmp.path}/x.mbtiles')..writeAsStringSync('no sqlite' * 100);
      expect(() => inspectMbtiles(bad.path), throwsA(isA<InvalidMbtilesException>()));
      expect(() => inspectMbtiles('${tmp.path}/nada.mbtiles'), throwsA(isA<InvalidMbtilesException>()));
      final db = AppDatabase.open('${tmp.path}/otra.db')..close();
      expect(() => inspectMbtiles(db.path!), throwsA(isA<InvalidMbtilesException>()));
    });

    test('lector de tiles con conversión XYZ/TMS', () {
      final reader = MbtilesReader.open('test/fixtures/mini.mbtiles')!;
      // Tile de Córdoba (-31.42, -64.18) en z12: x=1317, y=2424 (XYZ).
      expect(reader.tile(12, 1317, 2424), isNotNull);
      expect(reader.tile(12, 0, 0), isNull);
      reader.close();
      expect(MbtilesReader.open('${tmp.path}/nada.mbtiles'), isNull);
    });
  });

  group('recursos y config', () {
    test('importa con nombre único y progreso', () async {
      final rm = ResourceManager('${tmp.path}/resources');
      final src = File('${tmp.path}/foto.png')..writeAsBytesSync(List.filled(5000, 7));
      final calls = <int>[];
      expect(await rm.importFile(src.path, 'images', progress: (c, t) => calls.add(c)),
          'resources/images/foto.png');
      expect(await rm.importFile(src.path, 'images'), 'resources/images/foto_1.png');
      expect(calls.first, 0);
      expect(calls.last, 5000);
      expect(rm.list('images'), ['foto.png', 'foto_1.png']);
      expect(rm.resolve('resources/images/foto.png'), '${tmp.path}/resources/images/foto.png');
      expect(rm.resolve('/abs/x.png'), '/abs/x.png');
      expect(() => rm.list('otra'), throwsArgumentError);
    });

    test('copia cancelada no deja archivos a medias', () async {
      final rm = ResourceManager('${tmp.path}/resources');
      final src = File('${tmp.path}/big.mbtiles')..writeAsBytesSync(List.filled(300000, 1));
      await expectLater(
        rm.importFile(src.path, 'maps', progress: (c, t) {
          if (c > 0) throw CopyCancelled();
        }),
        throwsA(isA<CopyCancelled>()),
      );
      expect(rm.list('maps'), isEmpty);
    });

    test('formato de tamaños', () {
      expect(formatSize(512), '512 B');
      expect(formatSize(2048), '2 KB');
      expect(formatSize(5 * 1024 * 1024), '5.0 MB');
      expect(formatSize(3 * 1024 * 1024 * 1024), '3.0 GB');
    });

    test('config: defaults, puntos, guardado y compatibilidad', () {
      final path = '${tmp.path}/config.json';
      File(path).writeAsStringSync('{"gps": {"backend": "serial"}, "maps": {"default_zoom": 14}}');
      final c = AppConfig(path);
      expect(c.get<String>('gps.backend'), 'serial');
      expect(c.get<int>('gps.gpsd_port'), 2947); // default completado
      expect(c.get<double>('maps.default_zoom'), 14.0);
      expect(c.get<String>('no.existe', 'x'), 'x');
      c.set('roadbook.gpx_path', 'resources/routes/a.gpx');
      c.set('nuevo.anidado', 3);
      c.save();
      final again = AppConfig(path);
      expect(again.get<String>('roadbook.gpx_path'), 'resources/routes/a.gpx');
      expect(again.get<int>('nuevo.anidado'), 3);
      File(path).writeAsStringSync('{roto');
      expect(AppConfig(path).get<String>('gps.backend'), 'simulator');
    });
  });
}
