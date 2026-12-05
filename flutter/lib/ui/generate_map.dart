/// Botón "Generar desde la ruta": genera el mapa con progreso y lo activa.
library;

import 'package:flutter/material.dart';

import '../app/app_controller.dart';
import '../core/log.dart';
import '../services/map_generator.dart';

final _log = appLogger('generador');

/// Datos a dibujar a partir de la ruta activa.
RouteMap routeMapOf(AppController app) => RouteMap(
      line: app.routeLine,
      notes: [for (final e in app.roadbook.entries) (e.waypoint.latitud, e.waypoint.longitud, e.waypoint.nombre)],
    );

Future<String?> generateRouteMapDialog(BuildContext context, AppController app) async {
  final route = routeMapOf(app);
  if (route.line.isEmpty && route.notes.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('No hay waypoints activos para generar el mapa.')));
    return null;
  }
  final relative = app.resources.toRelative('maps', generatedMapName);
  // Soltar el archivo si es el mapa activo, antes de reemplazarlo.
  if (app.config.get<String>('maps.mbtiles_path') == relative) app.useMap(null);

  final progress = ValueNotifier<(int, int)>((0, 0));
  var cancel = false;
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Generando mapa de la ruta'),
      content: ValueListenableBuilder<(int, int)>(
        valueListenable: progress,
        builder: (ctx, p, child) => Column(mainAxisSize: MainAxisSize.min, children: [
          LinearProgressIndicator(value: p.$2 == 0 ? null : p.$1 / p.$2),
          const SizedBox(height: 8),
          Text(p.$2 == 0 ? 'Preparando…' : '${p.$1} de ${p.$2} tiles'),
        ]),
      ),
      actions: [TextButton(onPressed: () => cancel = true, child: const Text('Cancelar'))],
    ),
  );
  String? result;
  try {
    await generateMbtiles(
      app.resources.resolve(relative),
      route,
      progress: (d, t) => progress.value = (d, t),
      cancelled: () => cancel,
    );
    app.useMap(relative);
    result = relative;
  } catch (e, st) {
    if (!isGenerationCancelled(e)) _log.severe('No se pudo generar el mapa', e, st);
  }
  if (context.mounted) Navigator.of(context).pop();
  await dialog;
  progress.dispose();
  return result;
}
