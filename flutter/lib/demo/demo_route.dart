/// Ruta de la demo: los waypoints del Rally de Córdoba de la base de la 1.x.
library;

import '../core/models.dart';

List<Waypoint> demoWaypoints() => [
  Waypoint(id: 1, nombre: 'Parque de Servicios - Autódromo Cabalén', latitud: -31.578473, longitud: -64.367698, radio: 300.0, icono: 'generico', descripcion: 'Ubicación y layout del Parque de Servicios del Rally de Córdoba 2021.', ordenRuta: 1),
  Waypoint(id: 2, nombre: 'Largada Shakedown', latitud: -31.575018, longitud: -64.366411, radio: 200.0, icono: 'largada', descripcion: 'Punto de largada de las pruebas de shakedown, previas a la competencia.', ordenRuta: 2),
  Waypoint(id: 3, nombre: 'Llegada Shakedown', latitud: -31.572374, longitud: -64.361557, radio: 200.0, icono: 'llegada', descripcion: 'Punto de llegada del shakedown.', ordenRuta: 3),
  Waypoint(id: 4, nombre: 'PE Estancia - La Calera (Largada)', latitud: -31.332533, longitud: -64.356054, radio: 300.0, icono: 'largada', descripcion: 'Prueba Especial Nº 2 y 10. 12,42 km. Superficie de tierra/montaña.', ordenRuta: 4),
  Waypoint(id: 5, nombre: 'PE Estancia - La Calera (Llegada)', latitud: -31.341654, longitud: -64.351627, radio: 300.0, icono: 'llegada', descripcion: 'Llegada de la PE Estancia - La Calera.', ordenRuta: 5),
  Waypoint(id: 6, nombre: 'PE Temático RUS (Largada)', latitud: -31.403465, longitud: -64.456121, radio: 300.0, icono: 'largada', descripcion: 'Prueba Especial Nº 3 y 11. 2,90 km, la más corta del rally.', ordenRuta: 6),
  Waypoint(id: 7, nombre: 'PE Temático RUS (Llegada)', latitud: -31.403804, longitud: -64.455032, radio: 300.0, icono: 'llegada', descripcion: 'Llegada de la PE Temático RUS.', ordenRuta: 7),
  Waypoint(id: 8, nombre: 'PE / PSE Jac Motors Cabalén (Largada)', latitud: -31.575018, longitud: -64.366411, radio: 300.0, icono: 'largada', descripcion: 'PSE Nº 1 y 9 (nocturna) / PE Nº 4 y 12. Circuito dentro del autódromo.', ordenRuta: 8),
  Waypoint(id: 9, nombre: 'PE Jac Motors Cabalén (Llegada)', latitud: -31.578098, longitud: -64.364514, radio: 300.0, icono: 'llegada', descripcion: 'Llegada de la PE Jac Motors Cabalén.', ordenRuta: 9),
  Waypoint(id: 10, nombre: 'PE Pirelli Cabalén (Largada)', latitud: -31.577206, longitud: -64.367641, radio: 300.0, icono: 'largada', descripcion: 'PE Nº 6, 8, 14 y 16. 9,54 km.', ordenRuta: 10),
  Waypoint(id: 11, nombre: 'PE Pirelli Cabalén (Llegada)', latitud: -31.579039, longitud: -64.363999, radio: 300.0, icono: 'llegada', descripcion: 'Llegada de la PE Pirelli Cabalén.', ordenRuta: 11),
  Waypoint(id: 12, nombre: 'PE Berta YPF (Largada)', latitud: -31.632018, longitud: -64.397012, radio: 300.0, icono: 'largada', descripcion: 'PE Nº 5, 7, 13 y 15. 2,87 km, circuito tipo rallycross.', ordenRuta: 12),
  Waypoint(id: 13, nombre: 'PE Berta YPF (Llegada)', latitud: -31.634255, longitud: -64.396522, radio: 300.0, icono: 'llegada', descripcion: 'Llegada de la PE Berta YPF.', ordenRuta: 13),
  Waypoint(id: 14, nombre: 'RZ Combustible Remoto', latitud: -31.401975, longitud: -64.447246, radio: 200.0, icono: 'fuente', descripcion: 'Zona de reabastecimiento de combustible remota, según Libro de Ruta.', ordenRuta: 14),
    ];
