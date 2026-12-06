/// Biblioteca: imágenes, audios, íconos, mapas y rutas de la instalación.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/resources.dart';
import '../theme.dart';
import '../widgets/file_browser.dart';

const categoryLabels = <String, String>{
  'images': 'Imágenes',
  'audio': 'Audio',
  'icons': 'Íconos',
  'maps': 'Mapas',
  'routes': 'Rutas',
};

const categoryExtensions = <String, List<String>>{
  'images': ['png', 'jpg', 'jpeg', 'gif', 'bmp', 'webp'],
  'audio': ['wav', 'mp3', 'ogg'],
  'icons': ['png', 'svg'],
  'maps': ['mbtiles'],
  'routes': ['gpx'],
};

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.app});
  final AppController app;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  String _category = 'images';
  String? _selected;

  ResourceManager get res => widget.app.resources;

  /// Rutas relativas que usa la app ahora (para no borrarlas sin avisar).
  Set<String> _inUse() {
    final app = widget.app;
    return {
      for (final w in app.waypoints.listAll()) ...[w.imagen, w.audio],
      app.config.get<String>('maps.mbtiles_path'),
      app.config.get<String>('roadbook.gpx_path'),
    }.whereType<String>().toSet();
  }

  Future<void> _import() async {
    final src = await pickFile(context,
        title: 'Importar a ${categoryLabels[_category]}', extensions: categoryExtensions[_category]!);
    if (src == null || !mounted) return;
    final rel = await importWithProgress(context, res, src, _category);
    if (rel != null) setState(() => _selected = rel.split('/').last);
  }

  Future<void> _delete(String name) async {
    final rel = res.toRelative(_category, name);
    final used = _inUse().contains(rel);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar archivo'),
        content: Text(used
            ? '"$name" está en uso (por un waypoint, el mapa o la ruta activa). ¿Eliminarlo igual?'
            : '¿Eliminar "$name" de la biblioteca?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    if (widget.app.config.get<String>('maps.mbtiles_path') == rel) widget.app.useMap(null);
    if (widget.app.config.get<String>('roadbook.gpx_path') == rel) widget.app.useRoute(null);
    res.delete(_category, name);
    setState(() => _selected = null);
  }

  Widget _preview(String name) {
    final path = res.absolute(_category, name);
    final file = File(path);
    final size = file.existsSync() ? formatSize(file.lengthSync()) : '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: switch (_category) {
          'images' || 'icons' when !name.toLowerCase().endsWith('.svg') =>
            Image.file(file, fit: BoxFit.contain, errorBuilder: (_, e, s) => const Center(child: Text('No se puede mostrar'))),
          'audio' => Center(
              child: FilledButton.icon(
                onPressed: widget.app.audio.available ? () => widget.app.audio.play(path) : null,
                icon: const Icon(Icons.play_arrow),
                label: Text(widget.app.audio.available ? 'Reproducir' : 'Sin salida de audio'),
              ),
            ),
          _ => const Center(child: Icon(Icons.insert_drive_file, size: 64, color: RbColors.muted)),
        },
      ),
      const SizedBox(height: 8),
      Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
      Text('${res.toRelative(_category, name)} · $size', style: const TextStyle(color: RbColors.muted, fontSize: 12)),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final files = res.list(_category);
    final selected = files.contains(_selected) ? _selected : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in resourceCategories)
            ChoiceChip(
              label: Text(categoryLabels[c] ?? c),
              selected: c == _category,
              onSelected: (_) => setState(() {
                _category = c;
                _selected = null;
              }),
            ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            width: 280,
            child: files.isEmpty
                ? const Center(child: Text('Vacío', style: TextStyle(color: RbColors.muted)))
                : ListView(children: [
                    for (final f in files)
                      ListTile(
                        dense: true,
                        selected: f == selected,
                        selectedTileColor: RbColors.hot.withValues(alpha: 0.12),
                        title: Text(f),
                        onTap: () => setState(() => _selected = f),
                      ),
                  ]),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: selected == null
                      ? const Center(child: Text('Sin selección', style: TextStyle(color: RbColors.muted)))
                      : _preview(selected),
                ),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  OutlinedButton.icon(
                    onPressed: selected == null ? null : () => _delete(selected),
                    icon: const Icon(Icons.delete),
                    label: const Text('Eliminar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                      onPressed: _import, icon: const Icon(Icons.download), label: const Text('Importar')),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }
}
