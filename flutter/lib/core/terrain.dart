/// Relieve ilustrativo para los mapas generados (port de la 1.x, sin numpy).
///
/// Es ruido "value noise" fractal determinístico en coordenadas del mundo,
/// así los tiles vecinos empalman sin costuras. Corre en Dart puro para poder
/// calcularse en un isolate aparte (no traba la pantalla).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';

const tileSize = 256;
const earthKm = 40075.016686;

const _low = [240.0, 234.0, 214.0];
const _high = [200.0, 184.0, 146.0];
const _green = [172.0, 204.0, 144.0];
const _contour = [160.0, 140.0, 105.0];

const _m32 = 0xFFFFFFFF;

/// Hash entero → [0, 1) (mismos valores que la 1.x).
double hash01(int ix, int iy, int seed) {
  var h = ((ix & _m32) * 374761393 & _m32) ^ ((iy & _m32) * 668265263 & _m32);
  h ^= (seed * 2654435761) & _m32;
  h = ((h ^ (h >> 13)) * 1274126177) & _m32;
  h ^= h >> 16;
  return (h & 0xFFFFFF) / 0x1000000;
}

double _valueNoise(double x, double y, int seed) {
  final x0 = x.floorToDouble(), y0 = y.floorToDouble();
  final fx = x - x0, fy = y - y0;
  final sx = fx * fx * (3 - 2 * fx), sy = fy * fy * (3 - 2 * fy);
  final ix = x0.toInt(), iy = y0.toInt();
  final n00 = hash01(ix, iy, seed), n10 = hash01(ix + 1, iy, seed);
  final n01 = hash01(ix, iy + 1, seed), n11 = hash01(ix + 1, iy + 1, seed);
  final top = n00 + (n10 - n00) * sx;
  final bottom = n01 + (n11 - n01) * sx;
  return top + (bottom - top) * sy;
}

double fbm(double x, double y, int seed, [int octaves = 5]) {
  var total = 0.0, amplitude = 1.0, frequency = 1.0, norm = 0.0;
  for (var o = 0; o < octaves; o++) {
    total += amplitude * _valueNoise(x * frequency, y * frequency, seed + o);
    norm += amplitude;
    amplitude *= 0.5;
    frequency *= 2.0;
  }
  return total / norm;
}

double _clamp(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);

/// Píxeles RGBA (256×256) del fondo de terreno del tile XYZ (z, tx, ty).
Uint8List terrainRgba(int z, int tx, int ty) {
  const n = tileSize + 2; // 1 px de borde para el sombreado sin costuras
  final scale = tileSize * math.pow(2, z).toDouble();
  const features = earthKm / 4.0;
  final height = Float64List(n * n), moisture = Float64List(n * n);
  for (var r = 0; r < n; r++) {
    final wy = ((r - 1) + 0.5 + ty * tileSize) / scale * features;
    for (var c = 0; c < n; c++) {
      final wx = ((c - 1) + 0.5 + tx * tileSize) / scale * features;
      height[r * n + c] = fbm(wx, wy, 7, 8);
      if (r > 0 && r < n - 1 && c > 0 && c < n - 1) {
        moisture[r * n + c] = fbm(wx * 1.7 + 31.0, wy * 1.7 - 17.0, 101, 6);
      }
    }
  }
  final pixelWorld = features / scale;
  final step = z >= 13 ? 1 / (const {13: 14, 14: 24}[z] ?? 36) : 0.0;
  final out = Uint8List(tileSize * tileSize * 4);
  for (var r = 1; r < n - 1; r++) {
    for (var c = 1; c < n - 1; c++) {
      final i = r * n + c;
      final dx = (height[i + 1] - height[i - 1]) / 2;
      final dy = (height[i + n] - height[i - n]) / 2;
      final shade = _clamp(1.0 + (dx - dy) / pixelWorld * 0.07, 0.84, 1.12);
      final h = height[i], m = moisture[i];
      final t = _clamp((h - 0.32) / 0.36, 0, 1);
      final g = _clamp((m - 0.48) / 0.14, 0, 1) * 0.85;
      double line = 0;
      if (step > 0) {
        final slope = math.sqrt(dx * dx + dy * dy);
        final offset = (h / step - (h / step).roundToDouble()).abs() * step;
        final distancePx = offset / math.max(slope, 1e-9);
        line = _clamp(1.0 - distancePx / 0.9, 0, 1) * 0.4;
      }
      final o = ((r - 1) * tileSize + (c - 1)) * 4;
      for (var k = 0; k < 3; k++) {
        var v = _low[k] * (1 - t) + _high[k] * t;
        v = v * (1 - g) + _green[k] * g;
        v *= shade;
        v = v * (1 - line) + _contour[k] * line;
        out[o + k] = _clamp(v, 0, 255).toInt(); // trunca, como astype(uint8)
      }
      out[o + 3] = 255;
    }
  }
  return out;
}

/// (oeste, sur, este, norte) que cubre los puntos más un margen.
(double, double, double, double) boundsWithMargin(List<LatLon> points, double marginKm) {
  final lats = points.map((p) => p.lat), lons = points.map((p) => p.lon);
  final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
  final dlat = marginKm / 111.32;
  final mid = (minLat + maxLat) / 2 * math.pi / 180;
  final dlon = marginKm / (111.32 * math.max(math.cos(mid), 0.1));
  return (lons.reduce(math.min) - dlon, minLat - dlat, lons.reduce(math.max) + dlon, maxLat + dlat);
}

/// Tiles XYZ (z, x, y) que cubren el rectángulo en cada zoom.
List<(int, int, int)> tilesFor((double, double, double, double) bounds, int minZoom, int maxZoom) {
  final (west, south, east, north) = bounds;
  final out = <(int, int, int)>[];
  for (var z = minZoom; z <= maxZoom; z++) {
    final a = deg2num(north, west, z), b = deg2num(south, east, z);
    for (var x = a.x; x <= b.x; x++) {
      for (var y = a.y; y <= b.y; y++) {
        out.add((z, x, y));
      }
    }
  }
  return out;
}
