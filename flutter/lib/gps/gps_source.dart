/// Fuentes de posición GPS de RoadBook Pi 2.0.
///
/// Tres backends intercambiables, todos expuestos como `Stream<GpsPosition>`:
/// - [SerialGpsSource]: NMEA directo del puerto serie (`/dev/serial0` en los
///   pines GPIO, o un dongle USB). Configura el puerto con `stty` y lo lee
///   como archivo: no necesita plugins nativos.
/// - [GpsdGpsSource]: el demonio gpsd por TCP (protocolo JSON).
/// - [SimulatorGpsSource]: recorre la ruta cargada a velocidad constante,
///   para desarrollo, demos y tests sin hardware.
///
/// Todos reintentan solos si el receptor se desconecta, y nunca bloquean la
/// interfaz (usan E/S asíncrona del event loop de Dart).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../core/config.dart';
import '../core/geo.dart';
import '../core/log.dart';
import '../core/models.dart';
import '../core/nmea.dart';
import 'gps_base.dart';

export 'gps_base.dart';

final _log = appLogger('gps');

// -------------------------------------------------------------------- serie

/// Combina GGA y RMC como la versión 1.x: GGA da la posición, RMC la
/// confirma con velocidad y rumbo; un GGA sin fix avisa la pérdida de señal.
class NmeaAssembler {
  double? _lat, _lon;

  /// Procesa una línea; devuelve una posición si corresponde emitir.
  GpsPosition? feed(String line) {
    line = line.trim();
    if (line.isEmpty || !verifyChecksum(line)) return null;
    final gga = parseGga(line);
    if (gga != null) {
      if (gga.hasFix) {
        _lat = gga.latitude;
        _lon = gga.longitude;
        return null;
      }
      return const GpsPosition.noFix();
    }
    final rmc = parseRmc(line);
    if (rmc == null) return null;
    if (!rmc.hasFix) return const GpsPosition.noFix();
    final lat = rmc.latitude ?? _lat, lon = rmc.longitude ?? _lon;
    if (lat == null || lon == null) return null;
    return GpsPosition(
      latitude: lat,
      longitude: lon,
      speed: rmc.speedKmh ?? 0,
      heading: rmc.heading,
      hasFix: true,
    );
  }
}

typedef PortConfigurator = Future<bool> Function(String port, int baud);

/// `stty -F <puerto> <baudios> raw -echo` (sin pyserial ni plugins).
Future<bool> sttyConfigure(String port, int baud) async {
  try {
    final r = await Process.run('stty', ['-F', port, '$baud', 'raw', '-echo']);
    if (r.exitCode != 0) {
      _log.warning('stty falló en $port: ${r.stderr}'.trim());
      return false;
    }
    return true;
  } on ProcessException catch (e) {
    _log.warning('No se pudo ejecutar stty: $e');
    return false;
  }
}

class SerialGpsSource extends GpsSource {
  SerialGpsSource({
    this.port = '/dev/serial0',
    this.baudrate = 9600,
    this.reconnectInterval = const Duration(seconds: 5),
    PortConfigurator? configure,
  }) : configure = configure ?? sttyConfigure;

  final String port;
  final int baudrate;
  final Duration reconnectInterval;
  final PortConfigurator configure;
  StreamSubscription<String>? _sub;
  Timer? _retry;

  @override
  String get name => 'serial';

  @override
  void run() => _open();

  Future<void> _open() async {
    if (!isRunning) return;
    final file = File(port);
    if (!file.existsSync()) {
      _log.warning('No existe el puerto $port');
      return _scheduleRetry();
    }
    // Solo los dispositivos de caracteres se configuran (un archivo de prueba no).
    if (FileSystemEntity.typeSync(port) != FileSystemEntityType.file) {
      await configure(port, baudrate);
    }
    _log.info('Leyendo NMEA de $port @ $baudrate baudios');
    final assembler = NmeaAssembler();
    _sub = file
        .openRead()
        .transform(latin1.decoder)
        .transform(const LineSplitter())
        .listen(
      (line) {
        final p = assembler.feed(line);
        if (p != null) emit(p);
      },
      onError: (Object e) => _log.warning('Error leyendo $port: $e'),
      onDone: () {
        _log.warning('Se cerró el puerto $port');
        _scheduleRetry();
      },
      cancelOnError: true,
    );
  }

  void _scheduleRetry() {
    _sub = null;
    if (!isRunning) return;
    _retry?.cancel();
    _retry = Timer(reconnectInterval, _open);
  }

  @override
  Future<void> close() async {
    _retry?.cancel();
    await _sub?.cancel();
    _sub = null;
  }
}

// --------------------------------------------------------------------- gpsd

/// Interpreta una línea JSON de gpsd; solo los mensajes TPV producen posición.
GpsPosition? parseGpsdLine(String line) {
  line = line.trim();
  if (line.isEmpty) return null;
  Object? msg;
  try {
    msg = jsonDecode(line);
  } on FormatException {
    return null;
  }
  if (msg is! Map || msg['class'] != 'TPV') return null;
  final mode = (msg['mode'] as num?)?.toInt() ?? 0; // 0/1 sin fix, 2 = 2D, 3 = 3D
  final lat = msg['lat'], lon = msg['lon'];
  if (mode < 2 || lat is! num || lon is! num) return const GpsPosition.noFix();
  return GpsPosition(
    latitude: lat.toDouble(),
    longitude: lon.toDouble(),
    speed: ((msg['speed'] as num?) ?? 0).toDouble() * 3.6,
    heading: (msg['track'] as num?)?.toDouble(),
    hasFix: true,
  );
}

class GpsdGpsSource extends GpsSource {
  GpsdGpsSource({
    this.host = '127.0.0.1',
    this.port = 2947,
    this.reconnectInterval = const Duration(seconds: 5),
  });

  final String host;
  final int port;
  final Duration reconnectInterval;
  Socket? _socket;
  StreamSubscription<String>? _sub;
  Timer? _retry;

  @override
  String get name => 'gpsd';

  @override
  void run() => _connect();

  Future<void> _connect() async {
    if (!isRunning) return;
    _log.info('Conectando a gpsd en $host:$port');
    try {
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 5));
      if (!isRunning) {
        s.destroy();
        return;
      }
      _socket = s;
      s.write('?WATCH={"enable":true,"json":true}\r\n');
      _sub = utf8.decoder
          .bind(s)
          .transform(const LineSplitter())
          .listen(
        (line) {
          final p = parseGpsdLine(line);
          if (p != null) emit(p);
        },
        onError: (Object e) => _log.warning('Error de gpsd: $e'),
        onDone: () {
          _log.warning('gpsd cerró la conexión');
          _scheduleRetry();
        },
        cancelOnError: true,
      );
    } on SocketException catch (e) {
      _log.severe('No se pudo conectar a gpsd: ${e.message}');
      _scheduleRetry();
    }
  }

  void _scheduleRetry() {
    _socket?.destroy();
    _socket = null;
    if (!isRunning) return;
    _retry?.cancel();
    _retry = Timer(reconnectInterval, _connect);
  }

  @override
  Future<void> close() async {
    _retry?.cancel();
    await _sub?.cancel();
    _socket?.destroy();
    _socket = null;
  }
}

// ------------------------------------------------------------------ fábrica

/// Crea la fuente según `gps.backend` de la configuración. El simulador
/// recorre [track] (la ruta GPX o los waypoints ordenados).
GpsSource createGpsSource(AppConfig config, {List<LatLon> track = const []}) {
  final reconnect = Duration(
      milliseconds: (config.get<double>('gps.reconnect_interval_seconds', 5.0)! * 1000).round());
  switch (config.get<String>('gps.backend', 'simulator')) {
    case 'serial':
      return SerialGpsSource(
        port: config.get<String>('gps.serial_port', '/dev/serial0')!,
        baudrate: config.get<int>('gps.serial_baudrate', 9600)!,
        reconnectInterval: reconnect,
      );
    case 'gpsd':
      return GpsdGpsSource(
        host: config.get<String>('gps.gpsd_host', '127.0.0.1')!,
        port: config.get<int>('gps.gpsd_port', 2947)!,
        reconnectInterval: reconnect,
      );
    default:
      return SimulatorGpsSource(
        track,
        speedKmh: config.get<double>('gps.simulator_speed_kmh', 50.0)!,
        interval: Duration(
            milliseconds:
                (config.get<double>('gps.simulator_interval_seconds', 1.0)! * 1000).round()),
      );
  }
}
