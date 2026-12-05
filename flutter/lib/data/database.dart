/// Base de datos SQLite, compatible con la de la versión 1.x.
///
/// Mismo esquema, mismas migraciones (001-003) y misma tabla
/// `schema_version`: una base creada por la 1.x se abre tal cual, y
/// una creada por la 2.0 también la puede abrir la 1.x.
library;

import 'dart:io';

import 'package:sqlite3/sqlite3.dart';

import '../core/log.dart';

final _log = appLogger('db');

/// Migraciones versionadas. El texto es idéntico al de
/// `database/migrations/*.sql` de la 1.x.
const Map<int, (String, String)> migrations = {
  1: (
    '001_initial_schema.sql',
    '''
CREATE TABLE IF NOT EXISTS waypoints (
    id             INTEGER PRIMARY KEY AUTOINCREMENT,
    nombre         TEXT NOT NULL,
    latitud        REAL NOT NULL,
    longitud       REAL NOT NULL,
    radio          REAL NOT NULL DEFAULT 50,
    categoria      TEXT,
    imagen         TEXT,
    audio          TEXT,
    velocidad      REAL,
    angulo         REAL,
    prioridad      INTEGER NOT NULL DEFAULT 0,
    descripcion    TEXT,
    activo         INTEGER NOT NULL DEFAULT 1,
    re_triggerable INTEGER NOT NULL DEFAULT 1
);
CREATE INDEX IF NOT EXISTS idx_waypoints_activo ON waypoints (activo);
CREATE INDEX IF NOT EXISTS idx_waypoints_categoria ON waypoints (categoria);
'''
  ),
  2: (
    '002_actions.sql',
    '''
CREATE TABLE IF NOT EXISTS actions (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    waypoint_id INTEGER NOT NULL,
    orden       INTEGER NOT NULL,
    tipo        TEXT NOT NULL,
    payload     TEXT NOT NULL DEFAULT '{}',
    FOREIGN KEY (waypoint_id) REFERENCES waypoints (id) ON DELETE CASCADE
);
CREATE INDEX IF NOT EXISTS idx_actions_waypoint_orden ON actions (waypoint_id, orden);
'''
  ),
  3: (
    '003_roadbook_engine.sql',
    '''
ALTER TABLE waypoints ADD COLUMN icono TEXT NOT NULL DEFAULT 'generico';
ALTER TABLE waypoints ADD COLUMN orden_ruta INTEGER;
'''
  ),
};

class AppDatabase {
  AppDatabase._(this.db, this.path);

  final Database db;

  /// Ruta del archivo, o null si es una base en memoria.
  final String? path;

  /// Abre (o crea) la base en [path] y aplica migraciones pendientes.
  ///
  /// Si el archivo existe pero está corrupto (corte de energía en la
  /// Pi, sector dañado de la SD), se preserva con otro nombre y se
  /// arranca con una base nueva en vez de no arrancar.
  factory AppDatabase.open(String path) {
    final file = File(path)..parent.createSync(recursive: true);
    if (file.existsSync() && !_isValid(path)) _quarantine(file);
    final db = sqlite3.open(path);
    _configure(db);
    _log.info('Conectado a la base de datos: $path');
    return AppDatabase._(db, path)..applyMigrations();
  }

  factory AppDatabase.memory() {
    final db = sqlite3.openInMemory();
    _configure(db);
    return AppDatabase._(db, null)..applyMigrations();
  }

  static void _configure(Database db) {
    db.execute('PRAGMA foreign_keys = ON');
    // Igual que la 1.x: WAL + synchronous NORMAL, menos fsync en la SD.
    db.execute('PRAGMA journal_mode = WAL');
    db.execute('PRAGMA synchronous = NORMAL');
  }

  static bool _isValid(String path) {
    try {
      final db = sqlite3.open(path, mode: OpenMode.readOnly);
      try {
        final r = db.select('PRAGMA integrity_check');
        return r.isNotEmpty && r.first.values.first == 'ok';
      } finally {
        db.close();
      }
    } on SqliteException {
      return false;
    }
  }

  static void _quarantine(File file) {
    final ts = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[-:]'), '')
        .replaceAll('T', '_')
        .substring(0, 15);
    final name = file.uri.pathSegments.last;
    final dot = name.lastIndexOf('.');
    final stem = dot > 0 ? name.substring(0, dot) : name;
    final ext = dot > 0 ? name.substring(dot) : '';
    final target = '${file.parent.path}/$stem.corrupt-$ts$ext';
    _log.severe('Base de datos corrupta en ${file.path}: se preserva como $target');
    file.renameSync(target);
  }

  /// Versiones de migración ya aplicadas.
  Set<int> appliedVersions() {
    db.execute('''
      CREATE TABLE IF NOT EXISTS schema_version (
          version    INTEGER PRIMARY KEY,
          filename   TEXT NOT NULL,
          applied_at TEXT NOT NULL DEFAULT (datetime('now'))
      )''');
    return {for (final r in db.select('SELECT version FROM schema_version')) r['version'] as int};
  }

  /// Aplica en orden las migraciones pendientes; devuelve las aplicadas.
  List<int> applyMigrations() {
    final applied = appliedVersions();
    final done = <int>[];
    for (final version in migrations.keys.toList()..sort()) {
      if (applied.contains(version)) continue;
      final (filename, sql) = migrations[version]!;
      _log.info('Aplicando migración $filename');
      db.execute('BEGIN');
      try {
        db.execute(sql);
        db.execute('INSERT INTO schema_version (version, filename) VALUES (?, ?)', [version, filename]);
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
      done.add(version);
    }
    return done;
  }

  void close() {
    db.close();
    _log.info('Conexión a base de datos cerrada');
  }
}
