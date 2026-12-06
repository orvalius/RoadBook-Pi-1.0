/// Formatos de distancia como en la 1.x (coma decimal, metros redondeados a 10).
library;

String formatKm(double meters) => (meters / 1000).toStringAsFixed(2).replaceAll('.', ',');

String formatDistance(double meters) {
  if (meters < 1000) return '${((meters / 10) + 0.5).floor() * 10} m';
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

String formatDuration(Duration d) {
  final s = d.inSeconds;
  if (s < 60) return '${s}s';
  if (s < 3600) return '${s ~/ 60}m ${s % 60}s';
  return '${s ~/ 3600}h ${(s % 3600) ~/ 60}m';
}
