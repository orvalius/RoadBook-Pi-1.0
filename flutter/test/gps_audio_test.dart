import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/config.dart';
import 'package:roadbook_pi/core/models.dart';
import 'package:roadbook_pi/gps/gps_source.dart';
import 'package:roadbook_pi/services/audio.dart';

const rmc = r'$GPRMC,123519,A,4807.038,N,01131.000,E,022.4,084.4,230394,003.1,W*6A';
const gga = r'$GPGGA,123519,4807.038,N,01131.000,E,1,08,0.9,545.4,M,46.9,M,,*47';

String withChecksum(String body) {
  var c = 0;
  for (final u in body.codeUnits) {
    c ^= u;
  }
  return '\$$body*${c.toRadixString(16).toUpperCase().padLeft(2, '0')}';
}

void main() {
  group('NMEA combinado', () {
    test('GGA guarda la posición y RMC emite con velocidad y rumbo', () {
      final a = NmeaAssembler();
      expect(a.feed(gga), isNull);
      final p = a.feed(rmc)!;
      expect(p.hasFix, isTrue);
      expect(p.latitude, closeTo(48.1173, 1e-4));
      expect(p.speed, closeTo(41.48, 0.01));
      expect(p.heading, 84.4);
    });

    test('sin fix, checksum malo y basura', () {
      final a = NmeaAssembler();
      expect(a.feed(withChecksum('GPGGA,1,,,,,0,00,,,M,,M,,'))!.hasFix, isFalse);
      expect(a.feed(withChecksum('GPRMC,1,V,,,,,,,230394,,'))!.hasFix, isFalse);
      expect(a.feed(rmc.replaceFirst('*6A', '*00')), isNull);
      expect(a.feed('ruido'), isNull);
      expect(a.feed(''), isNull);
    });
  });

  group('gpsd', () {
    test('TPV con fix, sin fix y otros mensajes', () {
      final p = parseGpsdLine('{"class":"TPV","mode":3,"lat":-31.5,"lon":-64.3,"speed":10,"track":270}')!;
      expect((p.latitude, p.longitude, p.speed, p.heading), (-31.5, -64.3, 36.0, 270.0));
      expect(parseGpsdLine('{"class":"TPV","mode":1}')!.hasFix, isFalse);
      expect(parseGpsdLine('{"class":"SKY"}'), isNull);
      expect(parseGpsdLine('no json'), isNull);
    });

    test('se conecta, pide WATCH y emite posiciones', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final watch = Completer<String>();
      server.listen((c) {
        c.listen((d) {
          if (!watch.isCompleted) watch.complete(String.fromCharCodes(d));
          c.write('{"class":"VERSION"}\n{"class":"TPV","mode":2,"lat":-31.4,"lon":-64.2}\n');
        });
      });
      final src = GpsdGpsSource(port: server.port);
      final first = src.positions.first;
      src.start();
      expect(await watch.future.timeout(const Duration(seconds: 5)), contains('?WATCH'));
      final p = await first.timeout(const Duration(seconds: 5));
      expect((p.latitude, p.longitude), (-31.4, -64.2));
      await src.stop();
      await server.close();
    });

    test('sin servidor reintenta sin romper', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();
      final src = GpsdGpsSource(port: port, reconnectInterval: const Duration(milliseconds: 50));
      src.start();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(src.isRunning, isTrue);
      expect(src.last, isNull);
      await src.stop();
    });
  });

  group('serie', () {
    test('lee NMEA de un archivo (como el puerto) y emite', () async {
      final dir = Directory.systemTemp.createTempSync('rb_serial');
      final f = File('${dir.path}/tty')..writeAsStringSync('basura\r\n$gga\r\n$rmc\r\n');
      var configured = false;
      final src = SerialGpsSource(
          port: f.path,
          reconnectInterval: const Duration(seconds: 30),
          configure: (port, baud) async => configured = true);
      final first = src.positions.first;
      src.start();
      final p = await first.timeout(const Duration(seconds: 5));
      expect(p.latitude, closeTo(48.1173, 1e-4));
      expect(configured, isFalse); // un archivo común no se configura con stty
      await src.stop();
      dir.deleteSync(recursive: true);
    });

    test('puerto inexistente: espera y reintenta', () {
      fakeAsync((async) {
        final src = SerialGpsSource(port: '/dev/no-existe-rb', reconnectInterval: const Duration(seconds: 5));
        src.start();
        async.elapse(const Duration(seconds: 12));
        expect(src.isRunning, isTrue);
        src.stop();
        async.flushMicrotasks();
      });
    });
  });

  group('simulador', () {
    test('avanza por la ruta a la velocidad configurada y vuelve a empezar', () {
      fakeAsync((async) {
        // Tramo norte de ~1112 m; a 40 m/s (144 km/h) son ~28 ticks.
        final src = SimulatorGpsSource(
          [(lat: 0, lon: 0), (lat: 0.01, lon: 0), (lat: 0.01, lon: 0.01)],
          speedKmh: 144,
        );
        final got = <GpsPosition>[];
        src.positions.listen(got.add);
        src.start();
        async.flushMicrotasks();
        expect(got.single.latitude, 0);
        expect(got.single.heading, closeTo(0, 0.01));
        async.elapse(const Duration(seconds: 10));
        expect(got.last.latitude, closeTo(400 / 111195, 1e-5));
        async.elapse(const Duration(seconds: 25));
        expect(got.last.heading, closeTo(90, 0.5)); // ya dobló al este
        async.elapse(const Duration(seconds: 30));
        expect(got.last.longitude, lessThan(0.01)); // volvió a la largada
        expect(got.every((p) => p.hasFix && p.speed == 144), isTrue);
        src.stop();
        async.flushMicrotasks();
      });
    });

    test('sin ruta usa el recorrido por defecto', () {
      expect(SimulatorGpsSource(const []).track, hasLength(3));
    });

    test('la fábrica elige según la configuración', () {
      expect(createGpsSource(AppConfig.memory()), isA<SimulatorGpsSource>());
      expect(createGpsSource(AppConfig.memory({'gps': {'backend': 'gpsd'}})), isA<GpsdGpsSource>());
      final s = createGpsSource(AppConfig.memory({'gps': {'backend': 'serial', 'serial_baudrate': 115200}}));
      expect((s as SerialGpsSource).baudrate, 115200);
      expect(s.port, '/dev/serial0');
    });
  });

  group('audio', () {
    test('elige el primer reproductor disponible y le pasa el volumen', () async {
      final dir = Directory.systemTemp.createTempSync('rb_audio');
      final wav = File('${dir.path}/a.wav')..writeAsBytesSync([0]);
      final calls = <List<String>>[];
      final audio = AudioManager(
        volume: 0.5,
        find: (e) => e == 'paplay' ? '/usr/bin/paplay' : null,
        start: (exe, args) async {
          calls.add([exe, ...args]);
          return Process.start('true', []);
        },
      );
      expect(audio.playerName, 'paplay');
      await audio.play(wav.path);
      await audio.play('${dir.path}/no.wav');
      expect(calls, [
        ['/usr/bin/paplay', '--volume=32768', wav.path]
      ]);
      dir.deleteSync(recursive: true);
    });

    test('sin reproductor o deshabilitado: silencioso', () async {
      expect(AudioManager(find: (_) => null).available, isFalse);
      expect(AudioManager(enabled: false).available, isFalse);
    });
  });
}
