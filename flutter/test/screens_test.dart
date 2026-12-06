import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/app/app_controller.dart';
import 'package:roadbook_pi/core/log.dart';
import 'package:roadbook_pi/core/log_setup.dart';
import 'package:roadbook_pi/gps/gps_source.dart';
import 'package:roadbook_pi/main.dart';
import 'package:roadbook_pi/services/audio.dart';
import 'package:roadbook_pi/ui/screens/waypoints_screen.dart';
import 'package:roadbook_pi/ui/widgets/file_browser.dart';

class ManualGps extends GpsSource {
  @override
  String get name => 'manual';
  @override
  void run() {}
  @override
  Future<void> close() async {}
}

const gpx = '''<gpx xmlns="http://www.topografix.com/GPX/1/1"><trk><trkseg>
<trkpt lat="-31.60" lon="-64.30"/><trkpt lat="-31.50" lon="-64.35"/><trkpt lat="-31.40" lon="-64.40"/>
</trkseg></trk></gpx>''';

late Directory root;

AppController boot() {
  root = Directory.systemTemp.createTempSync('rb_screens');
  Directory('${root.path}/database').createSync();
  File('test/fixtures/roadbook_v1.db').copySync('${root.path}/database/roadbook.db');
  Directory('${root.path}/resources/maps').createSync(recursive: true);
  Directory('${root.path}/resources/routes').createSync(recursive: true);
  File('test/fixtures/mini.mbtiles').copySync('${root.path}/resources/maps/mini.mbtiles');
  File('${root.path}/resources/routes/ruta.gpx').writeAsStringSync(gpx);
  return AppController.boot(root.path,
      gpsFactory: (c, t) => ManualGps(), audio: AudioManager(enabled: false), logToFile: false);
}

Future<AppController> open(WidgetTester tester, String screen) async {
  await tester.binding.setSurfaceSize(const Size(800, 480));
  final app = boot();
  await tester.pumpWidget(RoadBookApp(app: app));
  await tester.tap(find.text(screen).first);
  await tester.pumpAndSettle();
  return app;
}

Future<void> close(WidgetTester tester, AppController app) async {
  app.events.cancelAll();
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(app.shutdown);
  root.deleteSync(recursive: true);
}

/// Falla mostrando el detalle completo (qué widget desborda y dónde).
void noErrors(WidgetTester tester, String step) {
  final e = tester.takeException();
  if (e == null) return;
  fail('[$step] ${e is FlutterError ? e.toStringDeep() : e}');
}

void main() {
  testWidgets('waypoints: alta, desactivar y baja actualizan la ruta', (tester) async {
    final app = await open(tester, 'Waypoints');
    expect(find.text(app.waypoints.listAll().first.nombre), findsOneWidget);

    noErrors(tester, 'lista');
    await tester.tap(find.text('Agregar'));
    await tester.pumpAndSettle();
    noErrors(tester, 'diálogo');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    expect(find.text('El nombre es obligatorio'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('nombre')), 'Control de paso');
    await tester.tap(find.byKey(const Key('guardar')));
    await tester.pumpAndSettle();
    noErrors(tester, 'alta');
    expect(app.roadbook.entries, hasLength(15));
    expect(app.waypoints.listAll().any((w) => w.nombre == 'Control de paso'), isTrue);

    final nuevo = app.waypoints.listAll().firstWhere((w) => w.nombre == 'Control de paso');
    await tester.scrollUntilVisible(find.byKey(ValueKey('wp-${nuevo.id}')), 200,
        scrollable: find.descendant(of: find.byType(WaypointsScreen), matching: find.byType(Scrollable)).first);
    await tester.tap(find.descendant(of: find.byKey(ValueKey('wp-${nuevo.id}')), matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    noErrors(tester, 'desactivar');
    expect(app.roadbook.entries, hasLength(14));

    await tester.tap(find.byKey(ValueKey('wp-${nuevo.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();
    expect(app.waypoints.listAll(), hasLength(14));
    noErrors(tester, 'final');
    await close(tester, app);
  });

  testWidgets('secuencia de acciones: agregar un paso y guardar', (tester) async {
    final app = await open(tester, 'Waypoints');
    final wp = app.waypoints.listAll().first;
    await tester.tap(find.byKey(ValueKey('wp-${wp.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Secuencia de acciones'));
    await tester.pumpAndSettle();
    expect(find.textContaining('se usa la de por defecto'), findsOneWidget);
    await tester.tap(find.text('Agregar paso'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar imagen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar log').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Pasó por el parque');
    await tester.tap(find.byKey(const Key('aceptar-paso')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Registrar log: "Pasó por el parque"'), findsOneWidget);
    await tester.tap(find.byKey(const Key('guardar-secuencia')));
    await tester.pumpAndSettle();
    final steps = app.actions.listForWaypoint(wp.id!);
    expect(steps.single.tipo, 'log_event');
    expect(steps.single.payload['message'], 'Pasó por el parque');
    noErrors(tester, 'final');
    await close(tester, app);
  });

  testWidgets('mapas y ruta: activar el mapa y el GPX de la biblioteca', (tester) async {
    final app = await open(tester, 'Mapas y ruta');
    expect(app.mapReader, isNull);
    expect(find.text('La pantalla de Navegación no mostrará mapa.'), findsOneWidget);

    await tester.tap(find.text('(sin mapa)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('mini.mbtiles').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Mapa de prueba · PNG · zoom 10–12'), findsOneWidget);
    await tester.tap(find.byKey(const Key('usar-mapa')));
    await tester.pumpAndSettle();
    expect(app.mapReader, isNotNull);
    expect(app.config.get<String>('maps.mbtiles_path'), 'resources/maps/mini.mbtiles');

    await tester.tap(find.text('(sin track)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ruta.gpx').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('3 puntos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('usar-ruta')));
    await tester.pumpAndSettle();
    expect(app.track, hasLength(3));
    // Se guardó en config.json, igual que la 1.x.
    expect(File('${root.path}/config.json').readAsStringSync(), contains('resources/routes/ruta.gpx'));
    noErrors(tester, 'final');
    await close(tester, app);
  });

  testWidgets('configuración: cambiar el GPS a gpsd y guardar', (tester) async {
    final app = await open(tester, 'Configuración');
    await tester.tap(find.text('gpsd'));
    await tester.pumpAndSettle();
    expect(find.text('Hay cambios sin guardar  '), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Host'), '192.168.0.10');
    await tester.tap(find.byKey(const Key('guardar-config')));
    await tester.pumpAndSettle();
    expect(app.config.get<String>('gps.backend'), 'gpsd');
    expect(app.config.get<String>('gps.gpsd_host'), '192.168.0.10');
    expect(File('${root.path}/config.json').readAsStringSync(), contains('"gpsd"'));
    noErrors(tester, 'final');
    await close(tester, app);
  });

  testWidgets('biblioteca y logs se muestran', (tester) async {
    configureLogging(console: false);
    final app = await open(tester, 'Biblioteca');
    await tester.tap(find.text('Mapas').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('mini.mbtiles'));
    await tester.pumpAndSettle();
    expect(find.textContaining('resources/maps/mini.mbtiles'), findsOneWidget);
    await tester.tap(find.text('Logs'));
    await tester.pumpAndSettle();
    appLogger('test').warning('aviso de prueba');
    await tester.pumpAndSettle();
    expect(find.textContaining('aviso de prueba'), findsOneWidget);
    noErrors(tester, 'final');
    await close(tester, app);
  });

  testWidgets('explorador de archivos: navega y elige un GPX', (tester) async {
    final dir = Directory.systemTemp.createTempSync('rb_usb');
    Directory('${dir.path}/PENDRIVE/rutas').createSync(recursive: true);
    File('${dir.path}/PENDRIVE/rutas/etapa1.gpx').writeAsStringSync(gpx);
    File('${dir.path}/PENDRIVE/rutas/foto.jpg').writeAsStringSync('x');
    String? picked;
    await tester.binding.setSurfaceSize(const Size(800, 480));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              picked = await pickFile(context, title: 'Elegí', extensions: ['gpx'], startDir: dir.path),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('PENDRIVE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('rutas'));
    await tester.pumpAndSettle();
    expect(find.text('foto.jpg'), findsNothing);
    await tester.tap(find.text('etapa1.gpx'));
    await tester.pumpAndSettle();
    expect(picked, '${dir.path}/PENDRIVE/rutas/etapa1.gpx');
    dir.deleteSync(recursive: true);
  });
}
