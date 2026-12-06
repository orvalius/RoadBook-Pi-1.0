# RoadBook Pi 2.0 (Flutter)

La aplicación de RoadBook Pi reescrita en **Dart + Flutter**, para correr en
la Raspberry Pi con [flutter-pi](https://github.com/ardera/flutter-pi)
(dibuja directo en la pantalla, sin escritorio).

- Mismos datos que la 1.x: `config.json`, `database/roadbook.db` y
  `resources/` (la carpeta se indica con `ROADBOOK_ROOT`).
- Pantallas: Navegación, Waypoints, Biblioteca, Mapas y ruta,
  Configuración y Logs, pensadas para pantalla táctil de 800×480.

## Instalar en la Pi

Ver [installer/README.md](installer/README.md). El paquete lo arma GitHub
Actions en cada cambio (artefacto `roadbook-pi-2.0-armv7`).

## Desarrollo

Requiere Flutter **3.44.x** (la última versión que soporta `flutterpi_tool`).

```bash
cd flutter
flutter pub get
flutter test                    # 80 tests
ROADBOOK_ROOT=.. flutter run -d linux   # en el escritorio, con los datos de la 1.x
```

Compilar para la Pi (ARMv7):

```bash
flutter pub global activate flutterpi_tool
flutterpi_tool build --arch=arm --cpu=generic --release
# resultado: build/flutter-pi/armv7-generic/
```

## Estructura

```
lib/
  core/       lógica pura (geo, giros, roadbook, navegación, eventos, NMEA,
              config, recursos, MBTiles, relieve del generador)
  data/       SQLite (migraciones compatibles con la 1.x) y repositorios
  gps/        fuentes de posición: serie, gpsd, simulador
  services/   audio y generador de mapas
  app/        AppController: arma el sistema (equivale a main.py de la 1.x)
  ui/         tema, mapa, tira de roadbook, tulipas y pantallas
test/         tests (fixtures: base real de la 1.x y mbtiles de prueba)
installer/    install.sh y servicio systemd para la Pi
```
