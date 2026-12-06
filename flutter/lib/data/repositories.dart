/// Repositorios de waypoints y acciones (mismas consultas que la 1.x).
library;

import 'dart:convert';

import '../core/models.dart';
import 'database.dart';

class WaypointNotFound implements Exception {
  WaypointNotFound(this.id);
  final int id;
  @override
  String toString() => 'No existe el waypoint $id';
}

class WaypointRepository {
  WaypointRepository(this.database);
  final AppDatabase database;

  List<Object?> _values(Waypoint w) => [
        w.nombre, w.latitud, w.longitud, w.radio, w.categoria, w.imagen,
        w.audio, w.velocidad, w.angulo, w.prioridad, w.descripcion,
        w.activo ? 1 : 0, w.reTriggerable ? 1 : 0, w.icono, w.ordenRuta,
      ];

  Waypoint create(Waypoint w) {
    database.db.execute('''
      INSERT INTO waypoints
        (nombre, latitud, longitud, radio, categoria, imagen, audio, velocidad,
         angulo, prioridad, descripcion, activo, re_triggerable, icono, orden_ruta)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', _values(w));
    return w.copy()..id = database.db.lastInsertRowId;
  }

  Waypoint get(int id) {
    final rows = database.db.select('SELECT * FROM waypoints WHERE id = ?', [id]);
    if (rows.isEmpty) throw WaypointNotFound(id);
    return Waypoint.fromRow(rows.first);
  }

  /// Ordenados por prioridad descendente y nombre, como en la 1.x.
  List<Waypoint> listAll({bool onlyActive = false}) {
    final where = onlyActive ? ' WHERE activo = 1' : '';
    return [
      for (final r in database.db.select(
          'SELECT * FROM waypoints$where ORDER BY prioridad DESC, nombre ASC'))
        Waypoint.fromRow(r),
    ];
  }

  Waypoint update(Waypoint w) {
    final id = w.id;
    if (id == null) throw ArgumentError('El waypoint no tiene id');
    database.db.execute('''
      UPDATE waypoints SET
        nombre = ?, latitud = ?, longitud = ?, radio = ?, categoria = ?,
        imagen = ?, audio = ?, velocidad = ?, angulo = ?, prioridad = ?,
        descripcion = ?, activo = ?, re_triggerable = ?, icono = ?, orden_ruta = ?
      WHERE id = ?''', [..._values(w), id]);
    if (database.db.updatedRows == 0) throw WaypointNotFound(id);
    return w;
  }

  void delete(int id) {
    database.db.execute('DELETE FROM waypoints WHERE id = ?', [id]);
    if (database.db.updatedRows == 0) throw WaypointNotFound(id);
  }

  void setActive(int id, bool activo) =>
      database.db.execute('UPDATE waypoints SET activo = ? WHERE id = ?', [activo ? 1 : 0, id]);
}

class ActionRepository {
  ActionRepository(this.database);
  final AppDatabase database;

  WaypointAction create(WaypointAction a) {
    database.db.execute(
      'INSERT INTO actions (waypoint_id, orden, tipo, payload) VALUES (?, ?, ?, ?)',
      [a.waypointId, a.orden, a.tipo, jsonEncode(a.payload)],
    );
    return WaypointAction(
      id: database.db.lastInsertRowId,
      waypointId: a.waypointId,
      orden: a.orden,
      tipo: a.tipo,
      payload: a.payload,
    );
  }

  List<WaypointAction> listForWaypoint(int waypointId) => [
        for (final r in database.db.select(
            'SELECT * FROM actions WHERE waypoint_id = ? ORDER BY orden ASC', [waypointId]))
          WaypointAction.fromRow(r),
      ];

  /// Reemplaza toda la secuencia del waypoint en una transacción.
  List<WaypointAction> replaceSequence(int waypointId, List<WaypointAction> actions) {
    final db = database.db;
    db.execute('BEGIN');
    try {
      db.execute('DELETE FROM actions WHERE waypoint_id = ?', [waypointId]);
      final created = [
        for (final (i, a) in actions.indexed)
          create(WaypointAction(waypointId: waypointId, orden: i, tipo: a.tipo, payload: a.payload)),
      ];
      db.execute('COMMIT');
      return created;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void deleteAllForWaypoint(int waypointId) =>
      database.db.execute('DELETE FROM actions WHERE waypoint_id = ?', [waypointId]);
}
