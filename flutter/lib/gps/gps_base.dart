/// Base de las fuentes de GPS y el simulador (sin dart:io: corre también en
/// la demo web).
library;

import 'dart:async';

import '../core/geo.dart';
import '../core/log.dart';
import '../core/models.dart';

final _log = appLogger('gps');

abstract class GpsSource {
  final _controller = StreamController<GpsPosition>.broadcast();
  GpsPosition? _last;
  bool _running = false;

  /// Posiciones a medida que llegan.
  Stream<GpsPosition> get positions => _controller.stream;

  /// Última posición conocida (o `null` si todavía no llegó ninguna).
  GpsPosition? get last => _last;

  bool get isRunning => _running;

  String get name;

  void start() {
    if (_running) return;
    _running = true;
    _log.info('GPS iniciado (backend=$name)');
    run();
  }

  Future<void> stop() async {
    if (!_running) return;
    _running = false;
    await close();
    _log.info('GPS detenido');
  }

  /// Lanza la lectura; debe volver enseguida y respetar [isRunning].
  void run();

  /// Libera los recursos del backend.
  Future<void> close();

  void emit(GpsPosition p) {
    if (!_running) return;
    _last = p;
    _controller.add(p);
  }
}

// ---------------------------------------------------------------- simulador

/// Recorre [track] en loop a [speedKmh], emitiendo cada [interval].
class SimulatorGpsSource extends GpsSource {
  SimulatorGpsSource(
    List<LatLon> track, {
    this.speedKmh = 50,
    this.interval = const Duration(seconds: 1),
  }) : track = track.length >= 2 ? track : _defaultTrack;

  static const List<LatLon> _defaultTrack = [
    (lat: -34.6037, lon: -58.3816),
    (lat: -34.6100, lon: -58.3900),
    (lat: -34.6200, lon: -58.4000),
  ];

  final List<LatLon> track;
  /// Se puede cambiar en marcha (la demo tiene un control de velocidad).
  double speedKmh;
  final Duration interval;
  Timer? _timer;
  int _segment = 0;
  double _along = 0; // metros recorridos dentro del segmento actual

  @override
  String get name => 'simulator';

  @override
  void run() {
    _segment = 0;
    _along = 0;
    _tick();
    _timer = Timer.periodic(interval, (_) => _tick());
  }

  void _tick() {
    emit(_current());
    _advance(speedKmh / 3.6 * interval.inMilliseconds / 1000);
  }

  GpsPosition _current() {
    final a = track[_segment], b = track[(_segment + 1) % track.length];
    final len = distanceBetween(a, b);
    final f = len == 0 ? 0.0 : (_along / len).clamp(0.0, 1.0);
    return GpsPosition(
      latitude: a.lat + (b.lat - a.lat) * f,
      longitude: a.lon + (b.lon - a.lon) * f,
      speed: speedKmh,
      heading: len == 0 ? null : bearingDeg(a, b),
      hasFix: true,
    );
  }

  void _advance(double meters) {
    _along += meters;
    // Al llegar al final vuelve a la largada (el último segmento no cierra el loop).
    for (var guard = 0; guard < track.length * 2; guard++) {
      final last = _segment >= track.length - 2;
      final len = distanceBetween(track[_segment], track[_segment + 1]);
      if (_along < len) return;
      _along -= len;
      _segment = last ? 0 : _segment + 1;
      if (last) _along = 0;
    }
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    _timer = null;
  }
}

