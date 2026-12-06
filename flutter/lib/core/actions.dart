/// Tipos de acción, descripción legible y despachador.
///
/// Port de `core/action_dispatcher.py` y `core/action_descriptions.py`.
library;

import 'log.dart';

final _log = appLogger('acciones');

enum ActionType {
  showImage('show_image', 'Mostrar imagen'),
  playAudio('play_audio', 'Reproducir audio'),
  wait('wait', 'Esperar'),
  hideImage('hide_image', 'Ocultar imagen'),
  logEvent('log_event', 'Registrar log'),
  runPlugin('run_plugin', 'Ejecutar plugin');

  const ActionType(this.value, this.label);
  final String value;
  final String label;

  static ActionType? fromValue(String value) {
    for (final t in values) {
      if (t.value == value) return t;
    }
    return null;
  }
}

/// Texto corto para mostrar un paso: "Esperar 5s", "Mostrar imagen: x.png".
String describeAction(String tipo, Map<String, Object?> payload) {
  final type = ActionType.fromValue(tipo);
  if (type == null) return tipo;
  String fileName() {
    final p = (payload['path'] as String?) ?? '';
    final name = p.split('/').last;
    return name.isEmpty ? '(sin archivo)' : name;
  }

  switch (type) {
    case ActionType.showImage:
    case ActionType.playAudio:
      return '${type.label}: ${fileName()}';
    case ActionType.wait:
      final s = payload['seconds'] ?? 0;
      return '${type.label} ${s}s';
    case ActionType.logEvent:
      final m = (payload['message'] as String?) ?? '';
      return m.isEmpty ? type.label : '${type.label}: "$m"';
    case ActionType.runPlugin:
      return '${type.label}: ${payload['plugin_name'] ?? '(sin nombre)'}';
    case ActionType.hideImage:
      return type.label;
  }
}

typedef ActionHandler = void Function(Map<String, Object?> payload);

class ActionDispatcher {
  final Map<ActionType, ActionHandler> _handlers = {};

  void register(ActionType type, ActionHandler handler) => _handlers[type] = handler;

  void execute(ActionType type, [Map<String, Object?>? payload]) {
    final handler = _handlers[type];
    if (handler == null) {
      _log.warning('No hay handler para ${type.value}, acción ignorada');
      return;
    }
    try {
      handler(payload ?? const {});
    } catch (e, st) {
      _log.severe('Error ejecutando ${type.value}', e, st);
    }
  }
}
