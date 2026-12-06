/// Pantalla de navegación (modo conducción): mapa offline a la izquierda,
/// tira de roadbook a la derecha (3:2, como un navegador de rally), barra de
/// lectura sobre el mapa y la imagen de los waypoints al frente.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../format.dart';
import '../map/nav_map.dart';
import '../widgets/roadbook_strip.dart';

class NavigationScreen extends StatelessWidget {
  const NavigationScreen({super.key, required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final st = app.roadbookState;
        return Stack(fit: StackFit.expand, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              flex: 3,
              child: Stack(fit: StackFit.expand, children: [
                NavMap(
                  tiles: app.mapTiles,
                  minNativeZoom: app.mapInfo?.minZoom,
                  maxNativeZoom: app.mapInfo?.maxZoom,
                  mapCenter: app.mapInfo?.bounds == null
                      ? null
                      : (
                          lat: (app.mapInfo!.bounds!.$2 + app.mapInfo!.bounds!.$4) / 2,
                          lon: (app.mapInfo!.bounds!.$1 + app.mapInfo!.bounds!.$3) / 2,
                        ),
                  route: app.routeLine,
                  notes: app.notePoints,
                  currentIndex: st?.currentIndex ?? 0,
                  position: app.position,
                  zoom: app.config.get<double>('maps.default_zoom', 15.0)!,
                ),
                Positioned(left: 8, right: 8, bottom: 8, child: IgnorePointer(child: _Readout(app: app))),
              ]),
            ),
            Expanded(flex: 2, child: RoadbookStrip(entries: app.roadbook.entries, state: st)),
          ]),
          if (app.overlayImage != null)
            GestureDetector(
              key: const Key('overlay'),
              onTap: app.hideImage,
              child: ColoredBox(
                color: Colors.black,
                child: Image.file(File(app.overlayImage!), fit: BoxFit.contain, gaplessPlayback: true),
              ),
            ),
        ]);
      },
    );
  }
}

class _Readout extends StatelessWidget {
  const _Readout({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final p = app.position;
    final String main;
    String detail = '';
    if (p == null) {
      main = 'Esperando señal GPS...';
    } else if (!p.hasFix) {
      final last = app.lastFix;
      main = last == null
          ? 'Sin fix GPS'
          : 'Sin fix GPS (última posición hace ${formatDuration(DateTime.now().difference(last))})';
    } else {
      main = '${p.latitude.toStringAsFixed(6)}, ${p.longitude.toStringAsFixed(6)}';
      detail = 'Velocidad: ${p.speed.toStringAsFixed(0)} km/h    '
          'Rumbo: ${p.heading == null ? '—' : '${p.heading!.toStringAsFixed(0)}°'}';
    }
    Widget pill(String t, double size) => Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)),
          child: Text(t, textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: size)),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      pill(main, 15),
      if (detail.isNotEmpty) pill(detail, 13),
    ]);
  }
}
