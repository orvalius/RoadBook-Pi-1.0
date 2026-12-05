import 'package:flutter_test/flutter_test.dart';
import 'package:roadbook_pi/core/geo.dart';
import 'package:roadbook_pi/core/models.dart';
import 'package:roadbook_pi/core/roadbook_engine.dart';
import 'package:roadbook_pi/core/turns.dart';

/// Camino que arranca en (0,0) y suma cada paso (~1,1 km por 0.01°).
List<LatLon> path(List<(double, double)> steps) {
  var lat = 0.0, lon = 0.0;
  final out = <LatLon>[(lat: lat, lon: lon)];
  for (final (dlat, dlon) in steps) {
    lat += dlat;
    lon += dlon;
    out.add((lat: lat, lon: lon));
  }
  return out;
}

const n = (0.01, 0.0), e = (0.0, 0.01), s = (-0.01, 0.0);

void main() {
  group('geo', () {
    test('haversine ~111 km por grado de latitud', () {
      expect(haversineDistance(0, 0, 1, 0), closeTo(111195, 50));
    });
    test('rumbos cardinales', () {
      const o = (lat: 0.0, lon: 0.0);
      expect(bearingDeg(o, (lat: 1.0, lon: 0.0)), closeTo(0, 0.01));
      expect(bearingDeg(o, (lat: 0.0, lon: 1.0)), closeTo(90, 0.01));
      expect(bearingDeg(o, (lat: -1.0, lon: 0.0)), closeTo(180, 0.01));
      expect(bearingDeg(o, (lat: 0.0, lon: -1.0)), closeTo(270, 0.01));
    });
    test('giro con signo pasa por el norte', () {
      expect(signedTurnDeg(350, 10), closeTo(20, 1e-9));
      expect(signedTurnDeg(10, 350), closeTo(-20, 1e-9));
      expect(signedTurnDeg(0, 180), 180);
      expect(signedTurnDeg(90, 90), 0);
    });
    test('diferencia angular', () {
      expect(angularDifference(350, 10), 20);
      expect(angularDifference(0, 180), 180);
    });
    test('mercator ida y vuelta', () {
      final f = deg2numFractional(-31.5, -64.3, 15);
      final back = num2deg(f.x, f.y, 15);
      expect(back.lat, closeTo(-31.5, 1e-9));
      expect(back.lon, closeTo(-64.3, 1e-9));
    });
  });

  group('giros', () {
    test('derecha e izquierda', () {
      final t = computeTurns(path([n, e, n]));
      expect(t.first, isNull);
      expect(t.last, isNull);
      expect(t[1]!.lado, 'derecha');
      expect(t[1]!.grados, 90);
      expect(t[1]!.texto, 'Derecha 90°');
      expect(t[1]!.rumboSalida, closeTo(90, 0.1));
      expect(t[2]!.texto, 'Izquierda 90°');
    });
    test('recto y horquilla', () {
      final t = computeTurns(path([n, n, s]));
      expect(t[1]!.texto, 'Recto');
      expect(t[1]!.severidad, '');
      expect(t[2]!.grados, 180);
      expect(t[2]!.severidad, 'horquilla');
    });
    test('severidad usa los grados que se muestran', () {
      for (final (a, g, sev) in [
        (30.0, 30, 'suave'),
        (46.0, 45, 'suave'),
        (60.0, 60, 'media'),
        (110.0, 110, 'cerrada'),
        (-150.0, 150, 'horquilla'),
      ]) {
        final t = Turn(angulo: a, rumboSalida: 0);
        expect(t.grados, g);
        expect(t.severidad, sev);
      }
    });
    test('notas superpuestas usan el siguiente punto distinto', () {
      final t = computeTurns(path([n, (0, 0), e]));
      expect(t[1]!.texto, 'Derecha 90°');
      expect(t[2]!.texto, 'Derecha 90°');
    });
    test('el track muestra la curva real', () {
      final wps = <LatLon>[(lat: 0, lon: 0), (lat: 0.02, lon: 0), (lat: 0.04, lon: 0)];
      final track = <LatLon>[
        (lat: 0, lon: 0), (lat: 0.01, lon: 0), (lat: 0.02, lon: 0),
        (lat: 0.02, lon: 0.01), (lat: 0.03, lon: 0.01), (lat: 0.04, lon: 0),
      ];
      expect(computeTurns(wps)[1]!.lado, 'recto');
      expect(computeTurns(wps, track)[1]!.texto, 'Derecha 90°');
    });
  });

  group('roadbook', () {
    List<Waypoint> wps() => [
          for (final (i, p) in path([n, e, n]).indexed)
            Waypoint(id: i + 1, nombre: 'WP$i', latitud: p.lat, longitud: p.lon, radio: 50),
        ];

    test('distancias y giros por nota', () {
      final entries = buildEntries(wps());
      expect(entries[0].distanciaParcialM, 0);
      expect(entries[1].distanciaParcialM, closeTo(1112, 2));
      expect(entries[3].distanciaTotalM, closeTo(3336, 5));
      expect(entries[0].giro, isNull);
      expect(entries[1].giro!.texto, 'Derecha 90°');
      expect(entries[0].endKind, 'largada');
      expect(entries[3].endKind, 'llegada');
    });

    test('avanza al entrar al radio y calcula progreso', () {
      final engine = RoadbookEngine(buildEntries(wps()));
      var st = engine.updatePosition(const GpsPosition(latitude: 0, longitude: 0, hasFix: true));
      expect(st.currentIndex, 1);
      st = engine.updatePosition(const GpsPosition(latitude: 0.005, longitude: 0, hasFix: true));
      expect(st.currentIndex, 1);
      expect(st.progressFraction, closeTo(0.5, 0.01));
      expect(st.distanceToNextM, closeTo(556, 2));
      expect(st.distanceTraveledM, closeTo(556, 2));
    });

    test('sin fix no avanza', () {
      final engine = RoadbookEngine(buildEntries(wps()));
      final st = engine.updatePosition(const GpsPosition.noFix());
      expect(st.currentIndex, 0);
      expect(st.distanceToNextM, isNull);
    });

    test('ruta vacía', () {
      final st = RoadbookEngine([]).updatePosition(const GpsPosition.noFix());
      expect(st.entries, isEmpty);
    });
  });
}
