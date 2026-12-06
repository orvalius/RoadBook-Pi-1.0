import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/app/app_controller.dart';
import 'package:roadbook_pi/core/models.dart';
import 'package:roadbook_pi/core/turns.dart';
import 'package:roadbook_pi/gps/gps_source.dart';
import 'package:roadbook_pi/main.dart';
import 'package:roadbook_pi/services/audio.dart';
import 'package:roadbook_pi/ui/map/mbtiles_tile_provider.dart';
import 'package:roadbook_pi/ui/map/nav_map.dart';
import 'package:roadbook_pi/ui/widgets/tulip.dart';

/// GPS manejado a mano desde el test.
class ManualGps extends GpsSource {
  @override
  String get name => 'manual';
  @override
  void run() {}
  @override
  Future<void> close() async {}
}

late Directory root;
late ManualGps gps;

AppController bootDemo({bool withMap = true}) {
  root = Directory.systemTemp.createTempSync('rb_ui');
  Directory('${root.path}/database').createSync();
  File('test/fixtures/roadbook_v1.db').copySync('${root.path}/database/roadbook.db');
  Directory('${root.path}/resources/maps').createSync(recursive: true);
  File('test/fixtures/mini.mbtiles').copySync('${root.path}/resources/maps/mini.mbtiles');
  if (withMap) {
    File('${root.path}/config.json')
        .writeAsStringSync('{"maps": {"mbtiles_path": "resources/maps/mini.mbtiles", "default_zoom": 12}}');
  }
  gps = ManualGps();
  return AppController.boot(root.path,
      gpsFactory: (c, t) => gps, audio: AudioManager(enabled: false), logToFile: false);
}

Future<void> tearDownApp(WidgetTester tester, AppController app) async {
  app.events.cancelAll();
  await tester.pumpWidget(const SizedBox());
  // El cierre usa E/S real (base, GPS): fuera del reloj simulado del test.
  await tester.runAsync(app.shutdown);
  root.deleteSync(recursive: true);
}

void main() {
  group('tulipa', () {
    test('derecha sale a la derecha, izquierda a la izquierda', () {
      const size = 100.0;
      expect(TulipPainter.exitTip(90, size).dx, greaterThan(size / 2 + 30));
      expect(TulipPainter.exitTip(-90, size).dx, lessThan(size / 2 - 30));
      expect(TulipPainter.exitTip(0, size).dx, closeTo(size / 2, 1e-9));
    });

    test('la horquilla baja corrida al costado, sin pisar la entrada', () {
      final tip = TulipPainter.exitTip(180, 100);
      expect(tip.dy, greaterThan(47)); // vuelve hacia abajo
      expect(tip.dx, greaterThan(65)); // corrida a la derecha de la entrada (x=50)
      expect(TulipPainter.exitTip(-180, 100).dx, lessThan(35));
    });

    testWidgets('se dibuja en todos los tonos y tipos', (tester) async {
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: [
          Tulip(),
          Tulip(kind: 'llegada', tone: TulipTone.passed),
          Tulip(turn: Turn(angulo: -120, rumboSalida: 0), tone: TulipTone.current, size: 64),
        ]),
      ));
      expect(find.byType(Tulip), findsNWidgets(3));
    });
  });

  test('mapa: desplazamiento adelante y escala', () {
    final p = offsetPoint((lat: 0, lon: 0), 90, 1000);
    expect(p.lat, closeTo(0, 1e-12));
    expect(p.lon, closeTo(1000 / 111195, 1e-9));
    expect(metersPerPixel(0, 0), closeTo(156543.03, 0.01));
    expect(metersPerPixel(60, 1), closeTo(156543.03 / 4, 0.01));
    expect(transparentPng.sublist(1, 4), 'PNG'.codeUnits);
  });

  testWidgets('arranca con la base de la 1.x y muestra mapa, tira y lectura', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 480));
    final app = bootDemo();
    expect(app.roadbook.entries, hasLength(14));
    expect(app.mapReader, isNotNull);
    await tester.pumpWidget(RoadBookApp(app: app));
    await tester.pump();
    expect(find.text('ROADBOOK'), findsOneWidget);
    expect(find.text('Esperando señal GPS...'), findsOneWidget);
    expect(find.byKey(const Key('nextTurn')), findsOneWidget);
    expect(find.text('Navegación'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Llega una posición en la largada: avanza a la nota 2 y aparece el vehículo.
    final first = app.roadbook.entries.first.waypoint;
    gps.emit(GpsPosition(latitude: first.latitud, longitude: first.longitud, speed: 42, heading: 90, hasFix: true));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(app.roadbookState!.currentIndex, 1);
    expect(find.textContaining('Velocidad: 42 km/h'), findsOneWidget);
    expect(find.byKey(const Key('vehicle')), findsOneWidget);

    // Pérdida de señal.
    gps.emit(const GpsPosition.noFix());
    await tester.pump();
    expect(find.textContaining('Sin fix GPS (última posición hace'), findsOneWidget);
    await tearDownApp(tester, app);
  });

  testWidgets('un waypoint con imagen la muestra al frente y un toque la oculta', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 480));
    final app = bootDemo(withMap: false);
    final wp = app.waypoints.get(1);
    File(app.resources.resolve(wp.imagen!))
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(transparentPng);
    await tester.pumpWidget(RoadBookApp(app: app));
    // Ir a otra pantalla: el evento debe volver a Navegación.
    await tester.tap(find.text('Logs'));
    await tester.pump();
    app.events.handleWaypoint(wp);
    await tester.pump();
    expect(app.overlayImage, isNotNull);
    expect(find.byKey(const Key('overlay')), findsOneWidget);
    await tester.tap(find.byKey(const Key('overlay')));
    await tester.pump();
    expect(find.byKey(const Key('overlay')), findsNothing);
    expect(find.textContaining('Sin mapa offline'), findsOneWidget);
    await tearDownApp(tester, app);
  });

  test('mapa vectorial: se informa y no se usa', () {
    final r = Directory.systemTemp.createTempSync('rb_vec');
    Directory('${r.path}/resources/maps').createSync(recursive: true);
    File('test/fixtures/vector.mbtiles').copySync('${r.path}/resources/maps/v.mbtiles');
    File('${r.path}/config.json').writeAsStringSync('{"maps": {"mbtiles_path": "resources/maps/v.mbtiles"}}');
    final app = AppController.boot(r.path,
        gpsFactory: (c, t) => ManualGps(), audio: AudioManager(enabled: false), logToFile: false);
    expect(app.mapReader, isNull);
    expect(app.mapError, contains('vectorial'));
    expect(app.roadbook.entries, isEmpty);
    app.shutdown();
  });
}
