/// Configuración en `config.json`, mismo formato que la versión 1.x.
///
/// Las claves se acceden con notación de puntos ("gps.backend"). Los
/// valores faltantes se completan con [defaultConfig].
library;

import 'dart:convert';
import 'dart:io';

import 'log.dart';

final _log = appLogger('config');

const String appVersion = '2.0.0';

Map<String, Object?> get defaultConfig => {
      'app_name': 'RoadBook Pi',
      'version': appVersion,
      'language': 'es',
      'gps': {
        'backend': 'simulator',
        'gpsd_host': '127.0.0.1',
        'gpsd_port': 2947,
        'serial_port': '/dev/serial0',
        'serial_baudrate': 9600,
        'simulator_interval_seconds': 1.0,
        'simulator_speed_kmh': 50.0,
        'reconnect_interval_seconds': 5.0,
      },
      'navigation': {'heading_tolerance_degrees': 45.0},
      'graphics': {'image_display_seconds': 5.0},
      'maps': {
        'mbtiles_path': null,
        'default_zoom': 15,
      },
      'display': {'fullscreen': true, 'width': 800, 'height': 480, 'on_screen_keyboard': true},
      'audio': {'enabled': true, 'volume': 0.8},
      'database': {'path': 'database/roadbook.db'},
      'plugins': {'enabled': <String>[]},
      'roadbook': {'gpx_path': null},
    };

/// Copia profunda con mapas `Map<String, Object?>` mutables. Los literales
/// como `{'gpx_path': null}` se infieren `Map<String, Null>` y no admitirían
/// después un `set` con un String.
Map<String, Object?> _normalize(Map<dynamic, dynamic> m) => {
      for (final e in m.entries)
        '${e.key}': e.value is Map ? _normalize(e.value as Map) : e.value,
    };

Map<String, Object?> _deepMerge(Map<dynamic, dynamic> base, Map<dynamic, dynamic> over) {
  final out = _normalize(base);
  over.forEach((k, v) {
    final b = out['$k'];
    out['$k'] = (b is Map && v is Map) ? _deepMerge(b, v) : (v is Map ? _normalize(v) : v);
  });
  return out;
}

class AppConfig {
  AppConfig(this.path) : _data = _normalize(defaultConfig) {
    load();
  }

  /// Configuración en memoria (no se guarda): útil para tests.
  AppConfig.memory([Map<String, Object?>? values])
      : path = null,
        _data = _deepMerge(defaultConfig, values ?? {});

  final String? path;
  Map<String, Object?> _data;

  void load() {
    final p = path;
    if (p == null) return;
    final file = File(p);
    if (!file.existsSync()) {
      _log.info('No existe $p: se usan valores por defecto');
      return;
    }
    try {
      final raw = jsonDecode(file.readAsStringSync());
      if (raw is Map) _data = _deepMerge(defaultConfig, raw);
    } on FormatException catch (e) {
      _log.severe('config.json inválido ($e): se usan valores por defecto');
    }
  }

  T? get<T>(String dotted, [T? fallback]) {
    Object? node = _data;
    for (final key in dotted.split('.')) {
      if (node is Map && node.containsKey(key)) {
        node = node[key];
      } else {
        return fallback;
      }
    }
    final value = node;
    if (value == null) return null;
    if (T == double && value is num) return value.toDouble() as T;
    if (T == int && value is num) return value.toInt() as T;
    if (value is T) return value as T;
    return fallback;
  }

  void set(String dotted, Object? value) {
    final keys = dotted.split('.');
    var node = _data;
    for (final key in keys.take(keys.length - 1)) {
      final next = node[key];
      if (next is Map<String, Object?>) {
        node = next;
      } else {
        final created = <String, Object?>{};
        node[key] = created;
        node = created;
      }
    }
    node[keys.last] = value;
  }

  void save() {
    final p = path;
    if (p == null) return;
    final file = File(p)..parent.createSync(recursive: true);
    final tmp = File('$p.tmp');
    tmp.writeAsStringSync(const JsonEncoder.withIndent('  ').convert(_data));
    tmp.renameSync(file.path);
  }

  Map<String, Object?> toJson() => _data;
}
