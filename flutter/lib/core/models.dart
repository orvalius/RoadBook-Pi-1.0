/// Modelo de dominio: waypoints, acciones y posiciones GPS.
///
/// Mismos campos y nombres de columna que la versión 1.x, para que la
/// 2.0 abra la base de datos existente sin migrar datos.
library;

import 'dart:convert';

/// Un waypoint geográfico que dispara eventos.
class Waypoint {
  Waypoint({
    this.id,
    required this.nombre,
    required this.latitud,
    required this.longitud,
    this.radio = 50,
    this.categoria,
    this.imagen,
    this.audio,
    this.velocidad,
    this.angulo,
    this.prioridad = 0,
    this.descripcion,
    this.activo = true,
    this.reTriggerable = true,
    this.icono = 'generico',
    this.ordenRuta,
  });

  int? id;
  String nombre;
  double latitud;
  double longitud;

  /// Radio de disparo en metros.
  double radio;
  String? categoria;

  /// Ruta relativa a la imagen asociada (acción por defecto).
  String? imagen;

  /// Ruta relativa al audio asociado (acción por defecto).
  String? audio;

  /// Velocidad mínima (km/h) para disparar, si se define.
  double? velocidad;

  /// Rumbo de aproximación requerido (grados), si se define.
  double? angulo;
  int prioridad;
  String? descripcion;
  bool activo;

  /// Si es false, dispara una única vez por sesión.
  bool reTriggerable;

  /// Pictograma para la tira del roadbook (puramente visual).
  String icono;

  /// Posición manual en la ruta cuando no hay track GPX.
  int? ordenRuta;

  factory Waypoint.fromRow(Map<String, Object?> row) => Waypoint(
        id: row['id'] as int?,
        nombre: row['nombre'] as String,
        latitud: (row['latitud'] as num).toDouble(),
        longitud: (row['longitud'] as num).toDouble(),
        radio: (row['radio'] as num).toDouble(),
        categoria: row['categoria'] as String?,
        imagen: row['imagen'] as String?,
        audio: row['audio'] as String?,
        velocidad: (row['velocidad'] as num?)?.toDouble(),
        angulo: (row['angulo'] as num?)?.toDouble(),
        prioridad: (row['prioridad'] as int?) ?? 0,
        descripcion: row['descripcion'] as String?,
        activo: (row['activo'] as int? ?? 1) != 0,
        reTriggerable: (row['re_triggerable'] as int? ?? 1) != 0,
        icono: (row['icono'] as String?) ?? 'generico',
        ordenRuta: row['orden_ruta'] as int?,
      );

  Waypoint copy() => Waypoint(
        id: id,
        nombre: nombre,
        latitud: latitud,
        longitud: longitud,
        radio: radio,
        categoria: categoria,
        imagen: imagen,
        audio: audio,
        velocidad: velocidad,
        angulo: angulo,
        prioridad: prioridad,
        descripcion: descripcion,
        activo: activo,
        reTriggerable: reTriggerable,
        icono: icono,
        ordenRuta: ordenRuta,
      );

  @override
  String toString() => 'Waypoint($id, $nombre)';
}

/// Un paso de la secuencia de acciones de un waypoint.
///
/// Se llama `WaypointAction` (y no `Action`) para no chocar con la
/// clase `Action` de Flutter.
class WaypointAction {
  WaypointAction({
    this.id,
    required this.waypointId,
    required this.orden,
    required this.tipo,
    Map<String, Object?>? payload,
  }) : payload = payload ?? {};

  int? id;
  int waypointId;
  int orden;

  /// Valor de [ActionType.value] (ej: "show_image", "wait").
  String tipo;
  Map<String, Object?> payload;

  factory WaypointAction.fromRow(Map<String, Object?> row) {
    final raw = row['payload'] as String?;
    return WaypointAction(
      id: row['id'] as int?,
      waypointId: row['waypoint_id'] as int,
      orden: row['orden'] as int,
      tipo: row['tipo'] as String,
      payload: raw == null || raw.isEmpty
          ? {}
          : (jsonDecode(raw) as Map).cast<String, Object?>(),
    );
  }
}

/// Lectura del GPS.
class GpsPosition {
  const GpsPosition({
    required this.latitude,
    required this.longitude,
    this.speed = 0,
    this.heading,
    this.hasFix = false,
  });

  /// Lectura sin fix (posición desconocida).
  const GpsPosition.noFix()
      : latitude = 0,
        longitude = 0,
        speed = 0,
        heading = null,
        hasFix = false;

  final double latitude;
  final double longitude;

  /// Velocidad en km/h.
  final double speed;

  /// Rumbo en grados (0 = norte), si el receptor lo informa.
  final double? heading;
  final bool hasFix;

  @override
  String toString() => hasFix
      ? 'GpsPosition($latitude, $longitude, ${speed.toStringAsFixed(1)} km/h)'
      : 'GpsPosition(sin fix)';
}
