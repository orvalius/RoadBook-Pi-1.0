/// Arma el sistema completo de RoadBook Pi 2.0 (el equivalente a main.py
/// de la 1.x): configuración, base de datos, recursos, motores, GPS, audio
/// y plugins. La interfaz solo escucha a este controlador.
///
/// Usa los mismos archivos que la 1.x (config.json, database/roadbook.db,
/// resources/), así que una instalación existente abre sin migrar nada.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/actions.dart';
import '../core/config.dart';
import '../core/event_engine.dart';
import '../core/geo.dart';
import '../core/log.dart';
import '../core/log_setup.dart';
import '../core/mbtiles.dart';
import '../core/models.dart';
import '../core/navigation_engine.dart';
import '../core/plugins.dart';
import '../core/resources.dart';
import '../core/roadbook_engine.dart';
import '../core/route.dart';
import '../data/database.dart';
import '../data/repositories.dart';
import '../gps/gps_source.dart';
import '../ui/map/mbtiles_tile_provider.dart';
import '../services/audio.dart';

final _log = appLogger('app');

typedef GpsFactory = GpsSource Function(AppConfig config, List<LatLon> track);

class AppController extends ChangeNotifier {
  AppController._({
    required this.root,
    required this.config,
    required this.db,
    required this.resources,
    required this.audio,
    required this.plugins,
    required GpsFactory gpsFactory,
  })  : _gpsFactory = gpsFactory,
        waypoints = WaypointRepository(db),
        actions = ActionRepository(db) {
    dispatcher
      ..register(ActionType.showImage, _showImage)
      ..register(ActionType.hideImage, (_) => hideImage())
      ..register(ActionType.playAudio, _playAudio)
      ..register(ActionType.logEvent, (p) => _log.info('EVENTO: ${p['message'] ?? ''}'))
      ..register(ActionType.runPlugin, _runPlugin);
    events = EventEngine(
      dispatcher,
      loadActions: actions.listForWaypoint,
      defaultImageSeconds: config.get<double>('graphics.image_display_seconds', 5.0)!,
    );
    navigation = NavigationEngine(
      headingToleranceDeg: config.get<double>('navigation.heading_tolerance_degrees', 45.0)!,
    )..onWaypointReached = events.handleWaypoint;
  }

  /// Arranca todo a partir de la carpeta de la instalación.
  static AppController boot(
    String root, {
    GpsFactory? gpsFactory,
    AudioManager? audio,
    bool logToFile = true,
  }) {
    if (logToFile) configureLogging(logFile: '$root/logs/roadbook.log');
    _log.info('=== Iniciando RoadBook Pi 2.0 ($root) ===');
    final config = AppConfig('$root/config.json');
    final resources = ResourceManager('$root/resources');
    final db = AppDatabase.open(_abs(root, config.get<String>('database.path', 'database/roadbook.db')!));
    final plugins = PluginManager();
    final loaded = plugins.loadEnabled(
      (config.get<List<Object?>>('plugins.enabled', const []) ?? const []).whereType<String>().toList(),
      '$root/logs',
    );
    if (loaded.isNotEmpty) _log.info('Plugins cargados: $loaded');
    final app = AppController._(
      root: root,
      config: config,
      db: db,
      resources: resources,
      audio: audio ??
          AudioManager(
            enabled: config.get<bool>('audio.enabled', true)!,
            volume: config.get<double>('audio.volume', 0.8)!,
          ),
      plugins: plugins,
      gpsFactory: gpsFactory ?? (c, t) => createGpsSource(c, track: t),
    );
    app.reloadRoute();
    app.reloadMap();
    app.startGps();
    return app;
  }

  static String _abs(String root, String p) => p.startsWith('/') ? p : '$root/$p';

  final String root;
  final AppConfig config;
  final AppDatabase db;
  final ResourceManager resources;
  final AudioManager audio;
  final PluginManager plugins;
  final WaypointRepository waypoints;
  final ActionRepository actions;
  final dispatcher = ActionDispatcher();
  late final EventEngine events;
  late final NavigationEngine navigation;
  final GpsFactory _gpsFactory;

  RoadbookEngine roadbook = RoadbookEngine(const []);
  RoadbookState? roadbookState;
  List<LatLon> track = const [];
  GpsSource? gps;
  StreamSubscription<GpsPosition>? _gpsSub;
  GpsPosition? position;
  DateTime? lastFix;

  MbtilesReader? mapReader;

  /// Proveedor de tiles del mapa activo (se crea una vez por mapa).
  MbtilesTileProvider? mapTiles;
  MbtilesInfo? mapInfo;
  String? mapError;

  /// Imagen que mostró un waypoint (ruta absoluta), o null.
  String? overlayImage;

  /// Pantalla pedida por un evento (0 = navegación) para que la UI salte.
  final screenRequests = StreamController<int>.broadcast();

  // ------------------------------------------------------------------ ruta

  /// Lista de puntos para dibujar: el track GPX, o la línea entre notas.
  List<LatLon> get routeLine => track.isNotEmpty
      ? track
      : [for (final e in roadbook.entries) (lat: e.waypoint.latitud, lon: e.waypoint.longitud)];

  List<LatLon> get notePoints =>
      [for (final e in roadbook.entries) (lat: e.waypoint.latitud, lon: e.waypoint.longitud)];

  /// Recarga waypoints y GPX (después de editar waypoints o cambiar la ruta).
  void reloadRoute() {
    final active = waypoints.listAll(onlyActive: true);
    navigation.loadWaypoints(active);
    final gpx = config.get<String>('roadbook.gpx_path');
    final (ordered, t) = resolveRoute(active, gpx == null ? null : resources.resolve(gpx));
    track = t;
    roadbook = RoadbookEngine(buildEntries(ordered, t));
    roadbookState = position == null ? null : roadbook.updatePosition(position!);
    _log.info('Ruta: ${ordered.length} notas, track de ${t.length} puntos');
    if (gps is SimulatorGpsSource) restartGps();
    notifyListeners();
  }

  // ----------------------------------------------------------------- mapa

  void reloadMap() {
    mapReader?.close();
    mapReader = null;
    mapTiles = null;
    mapInfo = null;
    mapError = null;
    final rel = config.get<String>('maps.mbtiles_path');
    if (rel != null && rel.isNotEmpty) {
      final path = resources.resolve(rel);
      try {
        mapInfo = inspectMbtiles(path);
        if (mapInfo!.isVector) {
          mapError = 'El mapa es vectorial (pbf): RoadBook Pi necesita tiles raster (png/jpg)';
          mapInfo = null;
        } else {
          mapReader = MbtilesReader.open(path);
          if (mapReader != null) mapTiles = MbtilesTileProvider(mapReader!);
        }
      } on InvalidMbtilesException catch (e) {
        mapError = e.toString();
      }
      if (mapError != null) _log.warning('Mapa: $mapError');
    }
    notifyListeners();
  }

  // ------------------------------------------------------------------ GPS

  void startGps() {
    final simTrack = track.length >= 2 ? track : notePoints;
    final source = _gpsFactory(config, simTrack);
    gps = source;
    _gpsSub = source.positions.listen(onPosition);
    source.start();
  }

  Future<void> stopGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    await gps?.stop();
    gps = null;
  }

  void restartGps() {
    unawaited(stopGps().then((_) => startGps()));
  }

  void onPosition(GpsPosition p) {
    position = p;
    if (p.hasFix) {
      lastFix = DateTime.now();
      navigation.updatePosition(p);
      roadbookState = roadbook.updatePosition(p);
    }
    notifyListeners();
  }

  // ------------------------------------------------------------- acciones

  void _showImage(Map<String, Object?> p) {
    final rel = p['path'];
    if (rel is! String || rel.isEmpty) return _log.warning("show_image sin 'path'");
    final path = resources.resolve(rel);
    if (!File(path).existsSync()) return _log.warning('show_image: no existe $path');
    overlayImage = path;
    screenRequests.add(0);
    notifyListeners();
  }

  void hideImage() {
    if (overlayImage == null) return;
    overlayImage = null;
    notifyListeners();
  }

  void _playAudio(Map<String, Object?> p) {
    final rel = p['path'];
    if (rel is! String || rel.isEmpty) return _log.warning("play_audio sin 'path'");
    unawaited(audio.play(resources.resolve(rel)));
  }

  void _runPlugin(Map<String, Object?> p) {
    final name = p['plugin_name'];
    final plugin = name is String ? plugins.get(name) : null;
    if (plugin == null) return _log.warning('run_plugin: plugin no cargado: $name');
    try {
      plugin.execute(p);
    } catch (e, st) {
      _log.severe('El plugin $name falló', e, st);
    }
  }

  // --------------------------------------------------- cambios desde la UI

  /// Activa otro mapa offline (ruta relativa de la biblioteca, o null).
  void useMap(String? relative) {
    config.set('maps.mbtiles_path', relative);
    config.save();
    reloadMap();
  }

  /// Activa otro track GPX (ruta relativa de la biblioteca, o null).
  void useRoute(String? relative) {
    config.set('roadbook.gpx_path', relative);
    config.save();
    reloadRoute();
  }

  /// Guarda la configuración y aplica lo que cambia en caliente.
  void applySettings() {
    config.save();
    audio.volume = config.get<double>('audio.volume', 0.8)!;
    events.defaultImageSeconds = config.get<double>('graphics.image_display_seconds', 5.0)!;
    restartGps();
    notifyListeners();
  }

  // ----------------------------------------------------------------- cierre

  /// Libera todo en orden inverso; cada paso es independiente para no dejar
  /// la base abierta si falla otro (importante en un apagado de la Pi).
  Future<void> shutdown() async {
    for (final (name, step) in <(String, FutureOr<void> Function())>[
      ('eventos', events.cancelAll),
      ('GPS', stopGps),
      ('audio', audio.stopAll),
      ('mapa', () => mapReader?.close()),
      ('base de datos', db.close),
    ]) {
      try {
        await step();
      } catch (e, st) {
        _log.severe('Error cerrando $name', e, st);
      }
    }
    await screenRequests.close();
    _log.info('=== RoadBook Pi finalizado ===');
  }
}
