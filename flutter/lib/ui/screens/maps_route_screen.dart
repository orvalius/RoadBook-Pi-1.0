/// Mapas y ruta: elegir/importar el mapa offline (.mbtiles) y el track de
/// la ruta (.gpx), con un resumen de cada archivo antes de usarlo.
library;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/mbtiles.dart';
import '../../core/resources.dart';
import '../../core/route.dart';
import '../theme.dart';
import '../widgets/file_browser.dart';

String describeMbtiles(MbtilesInfo info) {
  final zoom = info.minZoom == null
      ? 'sin tiles'
      : info.minZoom == info.maxZoom
          ? 'zoom ${info.minZoom}'
          : 'zoom ${info.minZoom}–${info.maxZoom}';
  var text = '${info.name} · ${info.format.toUpperCase()} · $zoom · ${formatSize(info.sizeBytes)}';
  if (info.isVector) text += '\n⚠ Tiles vectoriales: no se pueden dibujar (se necesita raster).';
  return text;
}

String describeGpx(GpxInfo info) =>
    '${info.pointCount} puntos · ${(info.lengthM / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

/// Generador de mapas: lo inyecta main (la 2.0 lo dibuja con el motor de Flutter).
typedef MapGenerator = Future<String?> Function(BuildContext context, AppController app);

class MapsRouteScreen extends StatefulWidget {
  const MapsRouteScreen({super.key, required this.app, this.generator});
  final AppController app;
  final MapGenerator? generator;

  @override
  State<MapsRouteScreen> createState() => _MapsRouteScreenState();
}

class _MapsRouteScreenState extends State<MapsRouteScreen> {
  String? _map, _route;
  String _status = '';

  AppController get app => widget.app;
  ResourceManager get res => app.resources;

  @override
  void initState() {
    super.initState();
    _map = app.config.get<String>('maps.mbtiles_path');
    _route = app.config.get<String>('roadbook.gpx_path');
  }

  List<String> _rels(String cat, String ext) =>
      [for (final f in res.list(cat)) if (f.toLowerCase().endsWith('.$ext')) res.toRelative(cat, f)];

  String _mapInfo(String? rel) {
    if (rel == null) return 'La pantalla de Navegación no mostrará mapa.';
    try {
      return describeMbtiles(inspectMbtiles(res.resolve(rel)));
    } on InvalidMbtilesException catch (e) {
      return '⚠ $e';
    }
  }

  String _routeInfo(String? rel) {
    if (rel == null) return 'Sin track: las notas se ordenan por "orden en la ruta" y se unen en línea recta.';
    try {
      return describeGpx(inspectGpx(res.resolve(rel)));
    } on InvalidGpxException catch (e) {
      return '⚠ $e';
    }
  }

  Future<void> _importMap() async {
    final src = await pickFile(context, title: 'Importar mapa offline', extensions: ['mbtiles']);
    if (src == null || !mounted) return;
    try {
      if (inspectMbtiles(src).isVector) {
        setState(() => _status = 'No se importó: tiene tiles vectoriales y RoadBook Pi solo dibuja mapas raster (PNG/JPG).');
        return;
      }
    } on InvalidMbtilesException catch (e) {
      setState(() => _status = 'No se importó: $e');
      return;
    }
    final rel = await importWithProgress(context, res, src, 'maps');
    if (rel != null) {
      setState(() {
        _map = rel;
        _status = 'Mapa importado. Tocá "Usar este mapa".';
      });
    }
  }

  Future<void> _importRoute() async {
    final src = await pickFile(context, title: 'Importar track GPX', extensions: ['gpx']);
    if (src == null || !mounted) return;
    try {
      inspectGpx(src);
    } on InvalidGpxException catch (e) {
      setState(() => _status = 'No se importó: $e');
      return;
    }
    final rel = await importWithProgress(context, res, src, 'routes');
    if (rel != null) {
      setState(() {
        _route = rel;
        _status = 'Ruta importada. Tocá "Usar esta ruta".';
      });
    }
  }

  Future<void> _generate() async {
    setState(() => _status = 'Generando el mapa de la ruta…');
    final rel = await widget.generator!(context, app);
    if (!mounted) return;
    setState(() {
      if (rel != null) _map = rel;
      _status = rel == null ? 'No se pudo generar el mapa (ver Logs).' : 'Mapa generado y activado.';
    });
  }

  Widget _box({
    required String title,
    required List<String> options,
    required String? value,
    required String noneLabel,
    required ValueChanged<String?> onChanged,
    required String info,
    required List<Widget> buttons,
  }) {
    return Card(
      color: RbColors.panel,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            key: ValueKey('$title-$value-${options.length}'),
            initialValue: options.contains(value) ? value : null,
            items: [
              DropdownMenuItem(value: null, child: Text(noneLabel)),
              for (final o in options) DropdownMenuItem(value: o, child: Text(o.split('/').last)),
            ],
            onChanged: onChanged,
          ),
          const SizedBox(height: 6),
          Text(info, style: const TextStyle(color: RbColors.muted, fontSize: 12.5)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: buttons),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeMap = app.config.get<String>('maps.mbtiles_path');
    final activeRoute = app.config.get<String>('roadbook.gpx_path');
    return ListView(padding: const EdgeInsets.all(10), children: [
      _box(
        title: 'Mapa offline (.mbtiles)',
        options: _rels('maps', 'mbtiles'),
        value: _map,
        noneLabel: '(sin mapa)',
        onChanged: (v) => setState(() => _map = v),
        info: _mapInfo(_map),
        buttons: [
          FilledButton(
            key: const Key('usar-mapa'),
            onPressed: _map == activeMap
                ? null
                : () => setState(() {
                      app.useMap(_map);
                      _status = _map == null ? 'Mapa desactivado.' : 'Mapa activado.';
                    }),
            child: const Text('Usar este mapa'),
          ),
          OutlinedButton(onPressed: _importMap, child: const Text('Importar…')),
          if (widget.generator != null)
            OutlinedButton(onPressed: _generate, child: const Text('Generar desde la ruta')),
        ],
      ),
      _box(
        title: 'Track de la ruta (.gpx)',
        options: _rels('routes', 'gpx'),
        value: _route,
        noneLabel: '(sin track)',
        onChanged: (v) => setState(() => _route = v),
        info: _routeInfo(_route),
        buttons: [
          FilledButton(
            key: const Key('usar-ruta'),
            onPressed: _route == activeRoute
                ? null
                : () => setState(() {
                      app.useRoute(_route);
                      _status = 'Ruta aplicada: ${app.roadbook.entries.length} notas.';
                    }),
            child: const Text('Usar esta ruta'),
          ),
          OutlinedButton(onPressed: _importRoute, child: const Text('Importar…')),
        ],
      ),
      if (_status.isNotEmpty)
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(_status, key: const Key('estado'), style: const TextStyle(color: RbColors.hot)),
        ),
    ]);
  }
}
