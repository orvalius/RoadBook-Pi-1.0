import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/actions.dart';
import 'package:roadbook_pi/core/event_engine.dart';
import 'package:roadbook_pi/core/models.dart';
import 'package:roadbook_pi/core/navigation_engine.dart';
import 'package:roadbook_pi/core/nmea.dart';

GpsPosition at(double lat, double lon, {double speed = 50, double? heading}) =>
    GpsPosition(latitude: lat, longitude: lon, speed: speed, heading: heading, hasFix: true);

void main() {
  group('navegación', () {
    late NavigationEngine nav;
    late List<String> fired;
    setUp(() {
      nav = NavigationEngine();
      fired = [];
      nav.onWaypointReached = (w) => fired.add(w.nombre);
    });

    test('dispara una vez al entrar, no mientras sigue adentro', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0, radio: 50)]);
      nav.updatePosition(at(0.001, 0)); // ~111 m afuera
      nav.updatePosition(at(0.0001, 0));
      nav.updatePosition(at(0, 0));
      expect(fired, ['A']);
    });

    test('re-disparable al salir y volver a entrar', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0)]);
      nav.updatePosition(at(0, 0));
      nav.updatePosition(at(0.01, 0));
      nav.updatePosition(at(0, 0));
      expect(fired, ['A', 'A']);
    });

    test('no re-disparable dispara una sola vez por sesión', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0, reTriggerable: false)]);
      nav.updatePosition(at(0, 0));
      nav.updatePosition(at(0.01, 0));
      nav.updatePosition(at(0, 0));
      expect(fired, ['A']);
    });

    test('condición de velocidad mínima', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0, velocidad: 60)]);
      nav.updatePosition(at(0, 0, speed: 40));
      expect(fired, isEmpty);
      nav.updatePosition(at(0.01, 0));
      nav.updatePosition(at(0, 0, speed: 70));
      expect(fired, ['A']);
    });

    test('condición de rumbo con tolerancia', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0, angulo: 90)]);
      nav.updatePosition(at(0, 0, heading: 200));
      nav.updatePosition(at(0.01, 0));
      nav.updatePosition(at(0, 0)); // sin rumbo
      nav.updatePosition(at(0.01, 0));
      nav.updatePosition(at(0, 0, heading: 120));
      expect(fired, ['A']);
    });

    test('inactivos y sin fix no disparan', () {
      nav.loadWaypoints([Waypoint(id: 1, nombre: 'A', latitud: 0, longitud: 0, activo: false)]);
      nav.updatePosition(at(0, 0));
      nav.loadWaypoints([Waypoint(id: 2, nombre: 'B', latitud: 0, longitud: 0)]);
      nav.updatePosition(const GpsPosition.noFix());
      expect(fired, isEmpty);
    });

    test('waypoint más cercano', () {
      nav.loadWaypoints([
        Waypoint(id: 1, nombre: 'Lejos', latitud: 1, longitud: 0),
        Waypoint(id: 2, nombre: 'Cerca', latitud: 0.01, longitud: 0),
      ]);
      expect(nav.nearest(at(0, 0))!.$1.nombre, 'Cerca');
    });
  });

  group('NMEA', () {
    const rmc = r'$GPRMC,123519,A,4807.038,N,01131.000,E,022.4,084.4,230394,003.1,W*6A';
    const gga = r'$GPGGA,123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,*47';

    test('checksum', () {
      expect(verifyChecksum(rmc), isTrue);
      expect(verifyChecksum(gga), isTrue);
      expect(verifyChecksum(r'$GPGGA,123519*00'), isFalse);
      expect(verifyChecksum('sin asterisco'), isFalse);
    });

    test('RMC: posición, velocidad en km/h y rumbo', () {
      final f = parseRmc(rmc)!;
      expect(f.hasFix, isTrue);
      expect(f.latitude, closeTo(48.1173, 1e-4));
      expect(f.longitude, closeTo(11.5167, 1e-4));
      expect(f.speedKmh, closeTo(22.4 * 1.852, 1e-6));
      expect(f.heading, 84.4);
    });

    test('GGA y hemisferio sur/oeste', () {
      expect(parseGga(gga)!.latitude, closeTo(48.1173, 1e-4));
      final south = parseRmc(r'$GPRMC,1,A,3130.000,S,06418.000,W,0,,230394,,*00')!;
      expect(south.latitude, closeTo(-31.5, 1e-9));
      expect(south.longitude, closeTo(-64.3, 1e-9));
      expect(south.heading, isNull);
    });

    test('sin fix y otras sentencias', () {
      expect(parseRmc(r'$GPRMC,1,V,,,,,,,230394,,*00')!.hasFix, isFalse);
      expect(parseGga(r'$GPGGA,1,,,,,0,00,,,M,,M,,*00')!.hasFix, isFalse);
      expect(parseRmc(gga), isNull);
      expect(parseGga(rmc), isNull);
    });
  });

  group('eventos', () {
    test('secuencia por defecto: imagen, audio, espera, ocultar, log', () {
      final engine = EventEngine(ActionDispatcher(), defaultImageSeconds: 3);
      final seq = engine.defaultActions(
          Waypoint(id: 7, nombre: 'Cruce', latitud: 0, longitud: 0, imagen: 'a.png', audio: 'b.wav'));
      expect([for (final a in seq) a.tipo],
          ['show_image', 'play_audio', 'wait', 'hide_image', 'log_event']);
      expect(seq[2].payload['seconds'], 3);
      expect(seq.last.payload['message'], 'Waypoint alcanzado: Cruce');
    });

    test('ejecuta con esperas en orden y limpia al terminar', () {
      fakeAsync((async) {
        final calls = <String>[];
        final d = ActionDispatcher()
          ..register(ActionType.showImage, (p) => calls.add('show ${p['path']}'))
          ..register(ActionType.hideImage, (_) => calls.add('hide'))
          ..register(ActionType.logEvent, (_) => calls.add('log'));
        final engine = EventEngine(d, defaultImageSeconds: 2);
        engine.handleWaypoint(Waypoint(id: 1, nombre: 'X', latitud: 0, longitud: 0, imagen: 'x.png'));
        expect(calls, ['show x.png']);
        expect(engine.activeSequences, 1);
        async.elapse(const Duration(milliseconds: 1900));
        expect(calls, ['show x.png']);
        async.elapse(const Duration(milliseconds: 200));
        expect(calls, ['show x.png', 'hide', 'log']);
        expect(engine.activeSequences, 0);
      });
    });

    test('usa la secuencia propia si existe', () {
      final calls = <String>[];
      final d = ActionDispatcher()..register(ActionType.logEvent, (p) => calls.add('${p['message']}'));
      final engine = EventEngine(d, loadActions: (id) => [
            WaypointAction(waypointId: id, orden: 0, tipo: 'log_event', payload: {'message': 'propia'}),
            WaypointAction(waypointId: id, orden: 1, tipo: 'tipo_inventado'),
          ]);
      engine.handleWaypoint(Waypoint(id: 1, nombre: 'X', latitud: 0, longitud: 0, imagen: 'x.png'));
      expect(calls, ['propia']);
    });

    test('un handler que falla no corta la secuencia', () {
      final calls = <String>[];
      final d = ActionDispatcher()
        ..register(ActionType.showImage, (_) => throw StateError('falla'))
        ..register(ActionType.logEvent, (_) => calls.add('log'));
      EventEngine(d, defaultImageSeconds: 0)
          .handleWaypoint(Waypoint(id: 1, nombre: 'X', latitud: 0, longitud: 0));
      expect(calls, ['log']);
    });

    test('descripciones legibles', () {
      expect(describeAction('wait', {'seconds': 5}), 'Esperar 5s');
      expect(describeAction('show_image', {'path': 'resources/images/a.png'}), 'Mostrar imagen: a.png');
      expect(describeAction('play_audio', {}), 'Reproducir audio: (sin archivo)');
      expect(describeAction('log_event', {'message': 'hola'}), 'Registrar log: "hola"');
      expect(describeAction('run_plugin', {'plugin_name': 'x'}), 'Ejecutar plugin: x');
      expect(describeAction('otro', {}), 'otro');
    });
  });
}
