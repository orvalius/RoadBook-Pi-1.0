/// Explorador de archivos táctil, para importar desde un pendrive.
///
/// flutter-pi no tiene diálogos del sistema: este reemplaza al
/// QFileDialog de la 1.x. Arranca en /media (donde Raspberry Pi OS monta
/// los pendrives) y filtra por extensión.
library;

import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/resources.dart';
import '../theme.dart';

/// Carpetas de inicio sugeridas, en orden: pendrives, home y raíz.
List<String> defaultStartDirs() {
  final home = Platform.environment['HOME'];
  return [
    for (final d in ['/media', '/mnt', if (home != null) home, '/'])
      if (Directory(d).existsSync()) d,
  ];
}

/// Muestra el explorador y devuelve la ruta elegida (o null).
Future<String?> pickFile(
  BuildContext context, {
  required String title,
  required List<String> extensions,
  String? startDir,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 640,
        height: 420,
        child: FileBrowser(
          title: title,
          extensions: extensions,
          startDir: startDir ?? (defaultStartDirs().firstOrNull ?? '/'),
        ),
      ),
    ),
  );
}

class FileBrowser extends StatefulWidget {
  const FileBrowser({super.key, required this.title, required this.extensions, required this.startDir});

  final String title;

  /// Extensiones aceptadas, en minúscula y sin punto (ej: ['gpx']).
  final List<String> extensions;
  final String startDir;

  @override
  State<FileBrowser> createState() => _FileBrowserState();
}

class _FileBrowserState extends State<FileBrowser> {
  late String _dir = widget.startDir;
  List<FileSystemEntity> _entries = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _accepts(String path) {
    final dot = path.lastIndexOf('.');
    return dot >= 0 && widget.extensions.contains(path.substring(dot + 1).toLowerCase());
  }

  String _name(FileSystemEntity e) => e.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? e.path;

  void _load() {
    try {
      final all = Directory(_dir).listSync(followLinks: true);
      final dirs = all.whereType<Directory>().where((d) => !_name(d).startsWith('.')).toList()
        ..sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
      final files = all.whereType<File>().where((f) => _accepts(f.path)).toList()
        ..sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
      setState(() {
        _entries = [...dirs, ...files];
        _error = null;
      });
    } on FileSystemException catch (e) {
      setState(() {
        _entries = [];
        _error = 'No se puede leer la carpeta: ${e.osError?.message ?? e.message}';
      });
    }
  }

  void _go(String dir) {
    _dir = dir;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final parent = Directory(_dir).parent.path;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        color: RbColors.box,
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(children: [
          Expanded(child: Text(widget.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          for (final d in defaultStartDirs())
            TextButton(onPressed: () => _go(d), child: Text(d == '/' ? 'Raíz' : _name(Directory(d)))),
          IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(_dir, style: const TextStyle(color: RbColors.muted, fontFamily: 'monospace', fontSize: 12)),
      ),
      const Divider(height: 1),
      Expanded(
        child: _error != null
            ? Center(child: Text(_error!, style: const TextStyle(color: RbColors.danger)))
            : ListView(children: [
                if (parent != _dir)
                  ListTile(
                    leading: const Icon(Icons.arrow_upward),
                    title: const Text('..'),
                    onTap: () => _go(parent),
                  ),
                for (final e in _entries)
                  e is Directory
                      ? ListTile(
                          leading: const Icon(Icons.folder, color: RbColors.hot),
                          title: Text(_name(e)),
                          onTap: () => _go(e.path),
                        )
                      : ListTile(
                          leading: const Icon(Icons.insert_drive_file),
                          title: Text(_name(e)),
                          trailing: Text(formatSize(_size(e)), style: const TextStyle(color: RbColors.muted)),
                          onTap: () => Navigator.pop(context, e.path),
                        ),
                if (_entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'No hay archivos ${widget.extensions.map((x) => '.$x').join(' / ')} en esta carpeta',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: RbColors.muted),
                    ),
                  ),
              ]),
      ),
    ]);
  }

  int _size(FileSystemEntity e) {
    try {
      return (e as File).lengthSync();
    } on FileSystemException {
      return 0;
    }
  }
}

/// Copia un archivo a la biblioteca mostrando el progreso, con opción de
/// cancelar. Devuelve la ruta relativa importada o null si se canceló/falló.
Future<String?> importWithProgress(
  BuildContext context,
  ResourceManager resources,
  String source,
  String category,
) async {
  final progress = ValueNotifier<double>(0);
  var cancelled = false;
  String? result;
  String? error;
  final dialog = showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Importando…'),
      content: ValueListenableBuilder<double>(
        valueListenable: progress,
        builder: (ctx, v, child) => Column(mainAxisSize: MainAxisSize.min, children: [
          Text(source.split('/').last),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: v),
          const SizedBox(height: 6),
          Text('${(v * 100).round()} %'),
        ]),
      ),
      actions: [TextButton(onPressed: () => cancelled = true, child: const Text('Cancelar'))],
    ),
  );
  try {
    result = await resources.importFile(source, category, progress: (c, t) {
      if (cancelled) throw CopyCancelled();
      progress.value = t == 0 ? 1 : c / t;
    });
  } on CopyCancelled {
    result = null;
  } on FileSystemException catch (e) {
    error = e.osError?.message ?? e.message;
  }
  if (context.mounted) Navigator.of(context).pop();
  await dialog;
  progress.dispose();
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo importar: $error')));
  }
  return result;
}
