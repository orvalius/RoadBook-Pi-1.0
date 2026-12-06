/// Configuración: GPS, audio, mapa y pantalla. Se guarda en config.json
/// (el mismo archivo y las mismas claves que la 1.x).
library;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/config.dart';
import '../theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.app});
  final AppController app;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  AppConfig get c => widget.app.config;
  late String _backend = c.get<String>('gps.backend', 'simulator')!;
  late final _serial = TextEditingController(text: c.get<String>('gps.serial_port', '/dev/serial0'));
  late int _baud = c.get<int>('gps.serial_baudrate', 9600)!;
  late final _host = TextEditingController(text: c.get<String>('gps.gpsd_host', '127.0.0.1'));
  late final _port = TextEditingController(text: '${c.get<int>('gps.gpsd_port', 2947)}');
  late double _simSpeed = c.get<double>('gps.simulator_speed_kmh', 50.0)!;
  late bool _audio = c.get<bool>('audio.enabled', true)!;
  late double _volume = c.get<double>('audio.volume', 0.8)!;
  late double _zoom = c.get<double>('maps.default_zoom', 15.0)!;
  late double _imageSeconds = c.get<double>('graphics.image_display_seconds', 5.0)!;
  late bool _keyboard = c.get<bool>('display.on_screen_keyboard', true)!;
  bool _dirty = false;

  @override
  void dispose() {
    _serial.dispose();
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _set(VoidCallback f) => setState(() {
        f();
        _dirty = true;
      });

  void _save() {
    c
      ..set('gps.backend', _backend)
      ..set('gps.serial_port', _serial.text.trim())
      ..set('gps.serial_baudrate', _baud)
      ..set('gps.gpsd_host', _host.text.trim())
      ..set('gps.gpsd_port', int.tryParse(_port.text.trim()) ?? 2947)
      ..set('gps.simulator_speed_kmh', _simSpeed)
      ..set('audio.enabled', _audio)
      ..set('audio.volume', _volume)
      ..set('maps.default_zoom', _zoom)
      ..set('graphics.image_display_seconds', _imageSeconds)
      ..set('display.on_screen_keyboard', _keyboard);
    widget.app.applySettings();
    setState(() => _dirty = false);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configuración guardada')));
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
        child: Text(t.toUpperCase(), style: const TextStyle(color: RbColors.muted, fontSize: 11, letterSpacing: 1.5)),
      );

  Widget _slider(String label, double value, double min, double max, int divisions, String text,
          ValueChanged<double> onChanged) =>
      Row(children: [
        SizedBox(width: 190, child: Text(label)),
        Expanded(child: Slider(value: value.clamp(min, max), min: min, max: max, divisions: divisions, onChanged: onChanged)),
        SizedBox(width: 70, child: Text(text, textAlign: TextAlign.right)),
      ]);

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Expanded(
        child: ListView(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), children: [
          _section('GPS'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'serial', label: Text('Puerto serie'), icon: Icon(Icons.cable)),
              ButtonSegment(value: 'gpsd', label: Text('gpsd'), icon: Icon(Icons.lan)),
              ButtonSegment(value: 'simulator', label: Text('Simulador'), icon: Icon(Icons.route)),
            ],
            selected: {_backend},
            onSelectionChanged: (s) => _set(() => _backend = s.first),
          ),
          const SizedBox(height: 10),
          if (_backend == 'serial')
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _serial,
                  decoration: const InputDecoration(labelText: 'Puerto (/dev/serial0 = pines GPIO)'),
                  onChanged: (_) => _set(() {}),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<int>(
                value: _baud,
                items: [for (final b in [4800, 9600, 38400, 57600, 115200]) DropdownMenuItem(value: b, child: Text('$b bps'))],
                onChanged: (v) => _set(() => _baud = v ?? 9600),
              ),
            ]),
          if (_backend == 'gpsd')
            Row(children: [
              Expanded(
                  child: TextField(
                      controller: _host,
                      decoration: const InputDecoration(labelText: 'Host'),
                      onChanged: (_) => _set(() {}))),
              const SizedBox(width: 10),
              SizedBox(
                  width: 120,
                  child: TextField(
                      controller: _port,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Puerto'),
                      onChanged: (_) => _set(() {}))),
            ]),
          if (_backend == 'simulator')
            _slider('Velocidad simulada', _simSpeed, 10, 150, 14, '${_simSpeed.round()} km/h',
                (v) => _set(() => _simSpeed = v)),
          _section('Audio'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(widget.app.audio.available || !_audio
                ? 'Sonido de los waypoints'
                : 'Sonido de los waypoints (no se encontró reproductor en el sistema)'),
            value: _audio,
            onChanged: (v) => _set(() => _audio = v),
          ),
          _slider('Volumen', _volume, 0, 1, 20, '${(_volume * 100).round()} %', (v) => _set(() => _volume = v)),
          _section('Mapa y pantalla'),
          _slider('Zoom inicial del mapa', _zoom, 10, 18, 8, '${_zoom.round()}', (v) => _set(() => _zoom = v)),
          _slider('Imagen de waypoint', _imageSeconds, 1, 30, 29, '${_imageSeconds.round()} s',
              (v) => _set(() => _imageSeconds = v)),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Teclado en pantalla (desactivar si hay teclado USB)'),
            value: _keyboard,
            onChanged: (v) => _set(() => _keyboard = v),
          ),
          const SizedBox(height: 8),
          Text('RoadBook Pi $appVersion · ${widget.app.root}',
              style: const TextStyle(color: RbColors.faint, fontSize: 11)),
        ]),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (_dirty) const Text('Hay cambios sin guardar  ', style: TextStyle(color: RbColors.hot)),
          FilledButton.icon(
            key: const Key('guardar-config'),
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Guardar'),
          ),
        ]),
      ),
    ]);
  }
}
