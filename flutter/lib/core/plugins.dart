/// Plugins integrados.
///
/// En la 1.x los plugins eran archivos Python cargados en caliente.
/// Una app Flutter compilada (AOT) no puede cargar código Dart en
/// tiempo de ejecución, así que en la 2.0 los plugins se compilan
/// dentro de la app y se habilitan por nombre en `plugins.enabled`.
library;

import 'dart:io';

import 'log.dart';

final _log = appLogger('plugins');

abstract class RoadBookPlugin {
  String get name;
  void onLoad() {}
  void execute(Map<String, Object?> payload);
}

/// Equivalente a `plugins/example_logger_plugin.py`: anota cada
/// ejecución en `logs/plugin_events.log`.
class ExampleLoggerPlugin extends RoadBookPlugin {
  ExampleLoggerPlugin(this.logPath);
  final String logPath;

  @override
  String get name => 'example_logger';

  @override
  void onLoad() => File(logPath).parent.createSync(recursive: true);

  @override
  void execute(Map<String, Object?> payload) {
    final ts = DateTime.now().toIso8601String().substring(0, 19);
    File(logPath).writeAsStringSync(
      "$ts | plugin '$name' ejecutado | payload=$payload\n",
      mode: FileMode.append,
    );
  }
}

class PluginManager {
  final Map<String, RoadBookPlugin> _plugins = {};

  /// Plugins disponibles en esta compilación (por nombre).
  static Map<String, RoadBookPlugin Function()> available(String logsDir) => {
        'example_logger': () => ExampleLoggerPlugin('$logsDir/plugin_events.log'),
      };

  void register(RoadBookPlugin plugin) {
    _plugins[plugin.name] = plugin;
    plugin.onLoad();
    _log.info('Plugin registrado: ${plugin.name}');
  }

  /// Habilita los plugins listados que existan en esta compilación.
  List<String> loadEnabled(List<String> names, String logsDir) {
    final catalog = available(logsDir);
    final loaded = <String>[];
    for (final n in names) {
      final factory = catalog[n];
      if (factory == null) {
        _log.warning("Plugin '$n' no está incluido en esta versión");
        continue;
      }
      register(factory());
      loaded.add(n);
    }
    return loaded;
  }

  RoadBookPlugin? get(String name) => _plugins[name];
  List<String> get names => _plugins.keys.toList();
}
