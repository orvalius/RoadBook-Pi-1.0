/// Demo web de RoadBook Pi 2.0: la pantalla de navegación real (mismo mapa,
/// tira de roadbook, tulipas y motores) corriendo en el navegador, con el
/// simulador recorriendo la ruta del Rally de Córdoba.
///
/// Se compila con: flutter build web -t lib/demo/web_main.dart
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

import '../core/geo.dart';
import '../core/models.dart';
import '../core/navigation_engine.dart';
import '../core/roadbook_engine.dart';
import '../gps/gps_base.dart';
import '../ui/format.dart';
import '../ui/map/nav_map.dart';
import '../ui/theme.dart';
import '../ui/widgets/roadbook_strip.dart';
import 'demo_route.dart';

void main() => runApp(const DemoApp());

/// Zooms y margen con que se generaron los tiles de la demo (tool/).
const demoMinZoom = 11, demoMaxZoom = 15, demoMarginKm = 3.0;

final _transparent = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

/// Todos los tiles de la demo en un solo archivo junto a la página
/// (demo_tiles.bin): [largo del índice u32][índice JSON "z/x/y": [inicio,
/// largo]][JPEGs]. Una sola descarga en vez de cientos.
class DemoTilePack extends TileProvider {
  DemoTilePack(this._index, this._data);

  static Future<DemoTilePack> load() async {
    // fetch del navegador (NetworkAssetBundle usa dart:io, que no existe en web).
    final response = await http.get(Uri.base.resolve('demo_tiles.bin'));
    if (response.statusCode != 200) throw StateError('HTTP ${response.statusCode}');
    final all = response.bodyBytes;
    final n = ByteData.sublistView(all).getUint32(0, Endian.little);
    final raw = jsonDecode(utf8.decode(all.sublist(4, 4 + n))) as Map<String, dynamic>;
    return DemoTilePack(
      {for (final e in raw.entries) e.key: ((e.value as List)[0] as int, (e.value as List)[1] as int)},
      Uint8List.sublistView(all, 4 + n),
    );
  }

  final Map<String, (int, int)> _index;
  final Uint8List _data;
  final _cache = <String, MemoryImage>{};

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final key = '${coordinates.z}/${coordinates.x}/${coordinates.y}';
    final at = _index[key];
    if (at == null) return MemoryImage(_transparent);
    return _cache.putIfAbsent(key, () => MemoryImage(Uint8List.sublistView(_data, at.$1, at.$1 + at.$2)));
  }
}

class DemoApp extends StatelessWidget {
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'RoadBook Pi 2.0 — demo',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const DemoScreen(),
      );
}

class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key});

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen> {
  late final List<Waypoint> _waypoints = demoWaypoints();
  late final List<LatLon> _line = [for (final w in _waypoints) (lat: w.latitud, lon: w.longitud)];
  late final List<RoadbookEntry> _entries = buildEntries(_waypoints);
  DemoTilePack? _tiles;
  late RoadbookEngine _engine;
  final _nav = NavigationEngine();
  SimulatorGpsSource? _sim;
  StreamSubscription<GpsPosition>? _sub;
  GpsPosition? _position;
  RoadbookState? _state;
  double _speed = 120;
  String? _banner;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    _nav.onWaypointReached = (w) {
      _bannerTimer?.cancel();
      setState(() => _banner = w.nombre);
      _bannerTimer = Timer(const Duration(seconds: 4), () => mounted ? setState(() => _banner = null) : null);
    };
    _restart();
    DemoTilePack.load().then((t) {
      if (mounted) setState(() => _tiles = t);
    }, onError: (Object e) => debugPrint('No se pudo cargar el mapa: $e'));
  }

  void _restart() {
    _sub?.cancel();
    _sim?.stop();
    _engine = RoadbookEngine(_entries);
    _nav.loadWaypoints(_waypoints);
    _position = null;
    _state = null;
    final sim = SimulatorGpsSource(_line, speedKmh: _speed);
    _sim = sim;
    _sub = sim.positions.listen((p) {
      _nav.updatePosition(p);
      setState(() {
        _position = p;
        _state = _engine.updatePosition(p);
      });
    });
    sim.start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _sim?.stop();
    _bannerTimer?.cancel();
    super.dispose();
  }

  Widget _readout() {
    final p = _position;
    final text = p == null
        ? 'Esperando señal GPS...'
        : '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}   ·   '
            '${p.speed.toStringAsFixed(0)} km/h   ·   rumbo ${p.heading?.toStringAsFixed(0) ?? '—'}°';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)),
      child: Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 14)),
    );
  }

  /// La pantalla de 800×480 de la Pi, tal cual.
  Widget _piScreen() {
    final st = _state;
    return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        flex: 3,
        child: Stack(fit: StackFit.expand, children: [
          NavMap(
            tiles: _tiles,
            noMapText: 'Cargando mapa…',
            minNativeZoom: demoMinZoom,
            maxNativeZoom: demoMaxZoom,
            route: _line,
            notes: _line,
            currentIndex: st?.currentIndex ?? 0,
            position: _position,
            zoom: 14,
          ),
          Positioned(left: 8, right: 8, bottom: 8, child: IgnorePointer(child: _readout())),
          if (_banner != null)
            Positioned(
              top: 10,
              left: 10,
              right: 60,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(color: RbColors.hot, borderRadius: BorderRadius.circular(8)),
                child: Row(children: [
                  const Icon(Icons.place, color: Colors.black, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('Waypoint alcanzado: $_banner',
                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                ]),
              ),
            ),
        ]),
      ),
      Expanded(flex: 2, child: RoadbookStrip(entries: _entries, state: st)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final total = _entries.isEmpty ? 0.0 : _entries.last.distanciaTotalM;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0E12),
      body: Column(children: [
        Container(
          color: RbColors.panel,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('RoadBook Pi 2.0',
                  style: TextStyle(color: RbColors.hot, fontWeight: FontWeight.w700, fontSize: 16)),
              Text('Demo en el navegador · Rally de Córdoba · ${_entries.length} notas · ${formatKm(total)} km',
                  style: const TextStyle(color: RbColors.muted, fontSize: 12.5)),
              SegmentedButton<double>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 60, label: Text('60 km/h')),
                  ButtonSegment(value: 120, label: Text('120')),
                  ButtonSegment(value: 250, label: Text('250')),
                  ButtonSegment(value: 500, label: Text('500')),
                ],
                selected: {_speed},
                onSelectionChanged: (s) => setState(() {
                  _speed = s.first;
                  _sim?.speedKmh = _speed;
                }),
              ),
              OutlinedButton.icon(
                onPressed: () => setState(_restart),
                icon: const Icon(Icons.replay, size: 18),
                label: const Text('Reiniciar'),
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: FittedBox(
                child: Container(
                  width: 800,
                  height: 480,
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF2A2F38), width: 10),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: ClipRRect(borderRadius: BorderRadius.circular(4), child: _piScreen()),
                ),
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(bottom: 6),
          child: Text(
            'Simulación: el GPS recorre la ruta solo. Mapa generado (relieve ilustrativo; ruta, notas y cuadrícula reales). '
            'Podés arrastrar el mapa; el botón naranja vuelve a seguir al vehículo.',
            textAlign: TextAlign.center,
            style: TextStyle(color: RbColors.faint, fontSize: 11),
          ),
        ),
      ]),
    );
  }
}
