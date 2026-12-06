/// Event Engine: ejecuta la secuencia de acciones de cada waypoint.
///
/// Port de `core/event_engine.py`. Las esperas usan [Timer] del event
/// loop de Dart (no hilos), así que todo corre en el hilo de la UI.
library;

import 'dart:async';

import 'actions.dart';
import 'log.dart';
import 'models.dart';

final _log = appLogger('eventos');

typedef ActionsLoader = List<WaypointAction> Function(int waypointId);

class ActionSequenceRunner {
  ActionSequenceRunner(this.actions, this.dispatcher, {this.onComplete});

  final List<WaypointAction> actions;
  final ActionDispatcher dispatcher;
  void Function()? onComplete;
  int _index = 0;
  Timer? _timer;
  bool _cancelled = false;

  void start() => _runNext();

  void cancel() {
    _cancelled = true;
    _timer?.cancel();
  }

  void _runNext() {
    while (!_cancelled) {
      if (_index >= actions.length) {
        onComplete?.call();
        return;
      }
      final action = actions[_index++];
      if (action.tipo == ActionType.wait.value) {
        final seconds = (action.payload['seconds'] as num?)?.toDouble() ?? 0;
        _timer = Timer(Duration(milliseconds: (seconds * 1000).round()), _runNext);
        return;
      }
      final type = ActionType.fromValue(action.tipo);
      if (type == null) {
        _log.warning('Tipo de acción desconocido: ${action.tipo}');
      } else {
        dispatcher.execute(type, action.payload);
      }
    }
  }
}

class EventEngine {
  EventEngine(this.dispatcher, {this.loadActions, this.defaultImageSeconds = 5});

  final ActionDispatcher dispatcher;
  final ActionsLoader? loadActions;
  double defaultImageSeconds;
  final List<ActionSequenceRunner> _active = [];

  int get activeSequences => _active.length;

  void handleWaypoint(Waypoint waypoint) {
    final actions = resolveActions(waypoint);
    if (actions.isEmpty) return;
    final runner = ActionSequenceRunner(actions, dispatcher);
    runner.onComplete = () => _active.remove(runner);
    _active.add(runner);
    _log.info('Secuencia de ${actions.length} paso(s) para ${waypoint.nombre}');
    runner.start();
  }

  void cancelAll() {
    for (final r in List.of(_active)) {
      r.cancel();
    }
    _active.clear();
  }

  /// Secuencia propia del waypoint o, si no tiene, la sintetizada a
  /// partir de sus campos `imagen` / `audio` (como en la 1.x).
  List<WaypointAction> resolveActions(Waypoint waypoint) {
    final id = waypoint.id;
    if (loadActions != null && id != null) {
      final custom = loadActions!(id);
      if (custom.isNotEmpty) return custom;
    }
    return defaultActions(waypoint);
  }

  List<WaypointAction> defaultActions(Waypoint wp) {
    final id = wp.id ?? -1;
    var order = 0;
    WaypointAction a(ActionType t, Map<String, Object?> p) =>
        WaypointAction(waypointId: id, orden: order++, tipo: t.value, payload: p);
    return [
      if (wp.imagen != null && wp.imagen!.isNotEmpty) a(ActionType.showImage, {'path': wp.imagen}),
      if (wp.audio != null && wp.audio!.isNotEmpty) a(ActionType.playAudio, {'path': wp.audio}),
      if (wp.imagen != null && wp.imagen!.isNotEmpty) ...[
        a(ActionType.wait, {'seconds': defaultImageSeconds}),
        a(ActionType.hideImage, {}),
      ],
      a(ActionType.logEvent, {'message': 'Waypoint alcanzado: ${wp.nombre}'}),
    ];
  }
}
