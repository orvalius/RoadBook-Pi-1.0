/// Mapa de navegación: mapa offline (MBTiles), ruta, notas y el vehículo.
///
/// El vehículo se anima suave entre lecturas del GPS (que llegan a 1 Hz) y
/// el mapa lo sigue con "mirada adelante": el centro se corre hacia donde
/// va, para que el vehículo quede en el tercio inferior y se vea lo que
/// viene. Si el usuario arrastra el mapa, deja de seguir hasta que toque
/// el botón de recentrar.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../core/geo.dart';
import '../../core/mbtiles.dart';
import '../../core/models.dart';
import '../theme.dart';
import 'mbtiles_tile_provider.dart';

/// Punto a [meters] de [p] con rumbo [bearing] (aprox. local, sobra para el mapa).
LatLon offsetPoint(LatLon p, double bearing, double meters) {
  final rad = bearing * math.pi / 180;
  final dLat = meters * math.cos(rad) / 111195.0;
  final dLon = meters * math.sin(rad) / (111195.0 * math.cos(p.lat * math.pi / 180));
  return (lat: p.lat + dLat, lon: p.lon + dLon);
}

/// Metros por píxel lógico en web mercator.
double metersPerPixel(double lat, double zoom) =>
    156543.03392 * math.cos(lat * math.pi / 180) / math.pow(2, zoom);

class NavMap extends StatefulWidget {
  const NavMap({
    super.key,
    this.reader,
    this.info,
    required this.route,
    required this.notes,
    this.currentIndex = 0,
    this.position,
    this.zoom = 15,
    this.lookAhead = 0.25,
  });

  final MbtilesReader? reader;
  final MbtilesInfo? info;

  /// Traza de la ruta (track GPX, o la línea entre notas si no hay GPX).
  final List<LatLon> route;

  /// Notas del roadbook en orden.
  final List<LatLon> notes;
  final int currentIndex;
  final GpsPosition? position;
  final double zoom;

  /// Fracción de la altura que el centro se adelanta al vehículo.
  final double lookAhead;

  @override
  State<NavMap> createState() => _NavMapState();
}

class _NavMapState extends State<NavMap> with SingleTickerProviderStateMixin {
  final _controller = MapController();
  late final AnimationController _anim;
  LatLon? _from, _to, _shown;
  double _heading = 0;
  bool _follow = true;
  bool _ready = false;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..addListener(_onTick);
  }

  @override
  void didUpdateWidget(NavMap old) {
    super.didUpdateWidget(old);
    final p = widget.position;
    if (p == null || !p.hasFix || identical(p, old.position)) return;
    final target = (lat: p.latitude, lon: p.longitude);
    if (p.heading != null) _heading = p.heading!;
    if (_shown == null) {
      _shown = _from = _to = target;
      _recenter();
      return;
    }
    _from = _shown;
    _to = target;
    _anim.forward(from: 0);
  }

  void _onTick() {
    final a = _from, b = _to;
    if (a == null || b == null) return;
    final t = Curves.linear.transform(_anim.value);
    setState(() => _shown = (lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t));
    if (_follow) _recenter();
  }

  void _recenter() {
    final v = _shown;
    if (v == null || !_ready) return;
    final zoom = _controller.camera.zoom;
    final ahead = _size.height * widget.lookAhead * metersPerPixel(v.lat, zoom);
    final c = offsetPoint(v, _heading, ahead);
    _controller.move(LatLng(c.lat, c.lon), zoom);
  }

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  LatLng _ll(LatLon p) => LatLng(p.lat, p.lon);

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final start = _shown ??
        (widget.notes.isNotEmpty
            ? widget.notes.first
            : info?.bounds != null
                ? (lat: (info!.bounds!.$2 + info.bounds!.$4) / 2, lon: (info.bounds!.$1 + info.bounds!.$3) / 2)
                : (lat: -31.42, lon: -64.18));
    final cur = widget.currentIndex.clamp(0, math.max(0, widget.notes.length - 1));
    return LayoutBuilder(builder: (context, constraints) {
      _size = constraints.biggest;
      return Stack(children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _ll(start),
            initialZoom: widget.zoom,
            minZoom: math.max(1, (info?.minZoom ?? 3) - 2).toDouble(),
            maxZoom: math.min(20, (info?.maxZoom ?? 17) + 2).toDouble(),
            backgroundColor: const Color(0xFF20262E),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom),
            onMapReady: () {
              _ready = true;
              _recenter();
            },
            onPositionChanged: (camera, hasGesture) {
              if (hasGesture && _follow) setState(() => _follow = false);
            },
          ),
          children: [
            if (widget.reader != null)
              TileLayer(
                tileProvider: MbtilesTileProvider(widget.reader!),
                minNativeZoom: info?.minZoom ?? 0,
                maxNativeZoom: info?.maxZoom ?? 19,
              ),
            if (widget.route.length >= 2)
              PolylineLayer(polylines: [
                Polyline(
                  points: [for (final p in widget.route) _ll(p)],
                  strokeWidth: 9,
                  color: Colors.black.withValues(alpha: 0.35),
                ),
                Polyline(points: [for (final p in widget.route) _ll(p)], strokeWidth: 5, color: RbColors.hot),
              ]),
            MarkerLayer(markers: [
              for (final (i, p) in widget.notes.indexed)
                Marker(
                  point: _ll(p),
                  width: 26,
                  height: 26,
                  child: _NoteDot(number: i + 1, state: i < cur ? -1 : (i == cur ? 0 : 1)),
                ),
              if (_shown != null)
                Marker(
                  point: _ll(_shown!),
                  width: 40,
                  height: 40,
                  child: Transform.rotate(
                    angle: _heading * math.pi / 180,
                    child: const CustomPaint(key: Key('vehicle'), painter: VehiclePainter()),
                  ),
                ),
            ]),
          ],
        ),
        if (widget.reader == null)
          const Positioned(
            top: 8,
            left: 8,
            child: _Badge(text: 'Sin mapa offline (cargalo en "Mapas y ruta")'),
          ),
        if (!_follow)
          Positioned(
            right: 10,
            top: 10,
            child: FloatingActionButton.small(
              key: const Key('recenter'),
              backgroundColor: RbColors.hot,
              onPressed: () {
                setState(() => _follow = true);
                _recenter();
              },
              child: const Icon(Icons.my_location, color: Colors.black),
            ),
          ),
      ]);
    });
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(6)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Text(text, style: const TextStyle(color: RbColors.ink, fontSize: 12)),
        ),
      );
}

class _NoteDot extends StatelessWidget {
  const _NoteDot({required this.number, required this.state});
  final int number;
  final int state; // -1 pasada, 0 actual, 1 próxima

  @override
  Widget build(BuildContext context) {
    final bg = state < 0 ? RbColors.dim : (state == 0 ? RbColors.hot : RbColors.ink);
    return Container(
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: RbColors.bg, width: 2),
      ),
      alignment: Alignment.center,
      child: Text('$number',
          style: TextStyle(
              color: state == 0 ? Colors.black : RbColors.bg, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

/// Flecha del vehículo apuntando hacia arriba (se rota con el rumbo).
class VehiclePainter extends CustomPainter {
  const VehiclePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final c = Offset(w / 2, h / 2);
    canvas.drawCircle(c, w * 0.46, Paint()..color = const Color(0x3300A2FF));
    final arrow = Path()
      ..moveTo(w / 2, h * 0.12)
      ..lineTo(w * 0.80, h * 0.82)
      ..lineTo(w / 2, h * 0.66)
      ..lineTo(w * 0.20, h * 0.82)
      ..close();
    canvas.drawPath(arrow, Paint()..color = const Color(0xFF00A2FF));
    canvas.drawPath(
        arrow,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(VehiclePainter old) => false;
}
