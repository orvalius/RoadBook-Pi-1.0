/// Parser de sentencias NMEA (GGA y RMC). Port de `core/nmea_parser.py`.
library;

bool verifyChecksum(String sentence) {
  final s = sentence.trim();
  final star = s.indexOf('*');
  if (star < 0) return false;
  final body = s.substring(0, star).replaceFirst(RegExp(r'^\$'), '');
  var calculated = 0;
  for (final c in body.codeUnits) {
    calculated ^= c;
  }
  final hex = s.substring(star + 1);
  if (hex.length < 2) return false;
  final expected = int.tryParse(hex.substring(0, 2), radix: 16);
  return expected != null && expected == calculated;
}

double _toDecimal(String raw, String direction) {
  final degLen = (direction == 'N' || direction == 'S') ? 2 : 3;
  final degrees = double.parse(raw.substring(0, degLen));
  final minutes = double.parse(raw.substring(degLen));
  final value = degrees + minutes / 60;
  return (direction == 'S' || direction == 'W') ? -value : value;
}

bool _isType(List<String> parts, String type) =>
    parts.isNotEmpty && parts[0].replaceFirst(r'$', '').endsWith(type);

/// Resultado de una sentencia con posición.
class NmeaFix {
  const NmeaFix({
    required this.hasFix,
    this.latitude,
    this.longitude,
    this.speedKmh,
    this.heading,
  });
  final bool hasFix;
  final double? latitude;
  final double? longitude;
  final double? speedKmh;
  final double? heading;
}

/// GGA: posición y calidad del fix. null si no es una sentencia GGA.
NmeaFix? parseGga(String sentence) {
  final parts = sentence.trim().split('*').first.split(',');
  if (!_isType(parts, 'GGA')) return null;
  final quality = parts.length > 6 ? int.tryParse(parts[6]) ?? 0 : 0;
  if (quality == 0 || parts.length < 6 || parts[2].isEmpty || parts[4].isEmpty) {
    return const NmeaFix(hasFix: false);
  }
  return NmeaFix(
    hasFix: true,
    latitude: _toDecimal(parts[2], parts[3]),
    longitude: _toDecimal(parts[4], parts[5]),
  );
}

/// RMC: posición, velocidad y rumbo. null si no es una sentencia RMC.
NmeaFix? parseRmc(String sentence) {
  final parts = sentence.trim().split('*').first.split(',');
  if (!_isType(parts, 'RMC')) return null;
  final status = parts.length > 2 ? parts[2] : 'V';
  if (status != 'A' || parts.length < 8 || parts[3].isEmpty || parts[5].isEmpty) {
    return const NmeaFix(hasFix: false);
  }
  final knots = double.tryParse(parts[7]) ?? 0;
  final heading = parts.length > 8 ? double.tryParse(parts[8]) : null;
  return NmeaFix(
    hasFix: true,
    latitude: _toDecimal(parts[3], parts[4]),
    longitude: _toDecimal(parts[5], parts[6]),
    speedKmh: knots * 1.852,
    heading: heading,
  );
}
