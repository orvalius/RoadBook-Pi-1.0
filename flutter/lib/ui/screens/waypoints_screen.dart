/// Waypoints: alta, edición, baja, activar/desactivar y secuencia de acciones.
library;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/models.dart';
import '../../data/repositories.dart';
import '../theme.dart';
import 'action_sequence_dialog.dart';

/// Íconos de la tira (mismas claves que la 1.x).
const iconChoices = <(String, String)>[
  ('generico', 'Genérico'),
  ('curva_izq', 'Curva a la izquierda'),
  ('curva_der', 'Curva a la derecha'),
  ('peligro', 'Peligro'),
  ('vado', 'Vado / agua'),
  ('recta', 'Recta'),
  ('largada', 'Largada'),
  ('llegada', 'Llegada'),
  ('stop', 'Stop'),
  ('fuente', 'Reabastecimiento'),
];

class WaypointsScreen extends StatefulWidget {
  const WaypointsScreen({super.key, required this.app});
  final AppController app;

  @override
  State<WaypointsScreen> createState() => _WaypointsScreenState();
}

class _WaypointsScreenState extends State<WaypointsScreen> {
  List<Waypoint> _items = [];
  int? _selected;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() => setState(() {
        _items = app.waypoints.listAll();
        if (_selected != null && !_items.any((w) => w.id == _selected)) _selected = null;
      });

  void _changed() {
    app.reloadRoute();
    _refresh();
  }

  Waypoint? get _current => _items.where((w) => w.id == _selected).firstOrNull;

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _edit([Waypoint? wp]) async {
    final result = await showDialog<Waypoint>(
      context: context,
      builder: (_) => WaypointDialog(app: app, waypoint: wp?.copy()),
    );
    if (result == null) return;
    if (result.id == null) {
      _selected = app.waypoints.create(result).id;
    } else {
      try {
        app.waypoints.update(result);
      } on WaypointNotFound {
        _snack('El waypoint ya no existe.');
      }
    }
    _changed();
  }

  Future<void> _delete(Waypoint wp) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar waypoint'),
        content: Text('¿Eliminar "${wp.nombre}" y su secuencia de acciones?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Eliminar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      app.waypoints.delete(wp.id!);
    } on WaypointNotFound {
      // Ya no estaba: igual se refresca.
    }
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Wrap(spacing: 8, runSpacing: 6, children: [
          FilledButton.icon(onPressed: _edit, icon: const Icon(Icons.add), label: const Text('Agregar')),
          OutlinedButton.icon(
              onPressed: cur == null ? null : () => _edit(cur), icon: const Icon(Icons.edit), label: const Text('Editar')),
          OutlinedButton.icon(
              onPressed: cur == null ? null : () => _delete(cur),
              icon: const Icon(Icons.delete),
              label: const Text('Eliminar')),
          OutlinedButton.icon(
            onPressed: cur == null
                ? null
                : () async {
                    await showDialog<void>(
                        context: context, builder: (_) => ActionSequenceDialog(app: app, waypoint: cur));
                    _refresh();
                  },
            icon: const Icon(Icons.playlist_play),
            label: const Text('Secuencia de acciones'),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: _items.isEmpty
            ? const Center(child: Text('No hay waypoints. Tocá "Agregar".', style: TextStyle(color: RbColors.muted)))
            : ListView.separated(
                itemCount: _items.length,
                separatorBuilder: (_, i) => const Divider(height: 1),
                itemBuilder: (_, i) {
                  final w = _items[i];
                  final actions = app.actions.listForWaypoint(w.id!).length;
                  return ListTile(
                    key: ValueKey('wp-${w.id}'),
                    selected: w.id == _selected,
                    selectedTileColor: RbColors.hot.withValues(alpha: 0.12),
                    onTap: () => setState(() => _selected = w.id),
                    onLongPress: () => _edit(w),
                    title: Text(w.nombre,
                        style: TextStyle(color: w.activo ? RbColors.ink : RbColors.dim, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${w.categoria ?? 'sin categoría'} · ${w.latitud.toStringAsFixed(5)}, '
                      '${w.longitud.toStringAsFixed(5)} · ${w.radio.toStringAsFixed(0)} m'
                      '${actions > 0 ? ' · $actions acciones' : ''}',
                      style: const TextStyle(color: RbColors.muted, fontSize: 12),
                    ),
                    trailing: Switch(
                      value: w.activo,
                      onChanged: (v) {
                        app.waypoints.setActive(w.id!, v);
                        _changed();
                      },
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

/// Formulario de un waypoint. Devuelve el waypoint editado, o null.
class WaypointDialog extends StatefulWidget {
  const WaypointDialog({super.key, required this.app, this.waypoint});
  final AppController app;
  final Waypoint? waypoint;

  @override
  State<WaypointDialog> createState() => _WaypointDialogState();
}

class _WaypointDialogState extends State<WaypointDialog> {
  final _form = GlobalKey<FormState>();
  late final Waypoint w = widget.waypoint ??
      Waypoint(
        nombre: '',
        latitud: widget.app.position?.hasFix == true ? widget.app.position!.latitude : 0,
        longitud: widget.app.position?.hasFix == true ? widget.app.position!.longitude : 0,
      );
  late final _nombre = TextEditingController(text: w.nombre);
  late final _lat = TextEditingController(text: w.latitud.toStringAsFixed(6));
  late final _lon = TextEditingController(text: w.longitud.toStringAsFixed(6));
  late final _radio = TextEditingController(text: w.radio.toStringAsFixed(0));
  late final _categoria = TextEditingController(text: w.categoria ?? '');
  late final _prioridad = TextEditingController(text: '${w.prioridad}');
  late final _orden = TextEditingController(text: w.ordenRuta?.toString() ?? '');
  late final _descripcion = TextEditingController(text: w.descripcion ?? '');

  @override
  void dispose() {
    for (final c in [_nombre, _lat, _lon, _radio, _categoria, _prioridad, _orden, _descripcion]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _number(String? v, double min, double max) {
    final n = double.tryParse((v ?? '').replaceAll(',', '.'));
    if (n == null) return 'Número inválido';
    if (n < min || n > max) return 'Entre $min y $max';
    return null;
  }

  double _parse(TextEditingController c) => double.parse(c.text.replaceAll(',', '.'));

  void _useGps() {
    final p = widget.app.position;
    if (p == null || !p.hasFix) return;
    _lat.text = p.latitude.toStringAsFixed(6);
    _lon.text = p.longitude.toStringAsFixed(6);
  }

  void _accept() {
    if (!_form.currentState!.validate()) return;
    w
      ..nombre = _nombre.text.trim()
      ..latitud = _parse(_lat)
      ..longitud = _parse(_lon)
      ..radio = _parse(_radio)
      ..categoria = _categoria.text.trim().isEmpty ? null : _categoria.text.trim()
      ..prioridad = int.tryParse(_prioridad.text.trim()) ?? 0
      ..ordenRuta = int.tryParse(_orden.text.trim())
      ..descripcion = _descripcion.text.trim().isEmpty ? null : _descripcion.text.trim();
    Navigator.pop(context, w);
  }

  Widget _media(String label, String category, String? value, ValueChanged<String?> onChanged) {
    final files = widget.app.resources.list(category);
    final rels = [for (final f in files) widget.app.resources.toRelative(category, f)];
    return DropdownButtonFormField<String?>(
            isExpanded: true,
      initialValue: rels.contains(value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: null, child: Text('(ninguno)')),
        for (final (i, f) in files.indexed) DropdownMenuItem(value: rels[i], child: Text(f)),
      ],
      onChanged: onChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(width: 10, height: 10);
    final hasFix = widget.app.position?.hasFix == true;
    return AlertDialog(
      title: Text(widget.waypoint == null ? 'Nuevo waypoint' : 'Editar waypoint'),
      content: SizedBox(
        width: 620,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                key: const Key('nombre'),
                controller: _nombre,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'El nombre es obligatorio' : null,
              ),
              gap,
              Row(children: [
                Expanded(
                    child: TextFormField(
                        controller: _lat,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        
                        decoration: const InputDecoration(labelText: 'Latitud'),
                        validator: (v) => _number(v, -90, 90))),
                gap,
                Expanded(
                    child: TextFormField(
                        controller: _lon,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        
                        decoration: const InputDecoration(labelText: 'Longitud'),
                        validator: (v) => _number(v, -180, 180))),
                IconButton(
                  tooltip: 'Usar la posición GPS actual',
                  onPressed: hasFix ? _useGps : null,
                  icon: const Icon(Icons.gps_fixed),
                ),
              ]),
              gap,
              Row(children: [
                Expanded(
                    child: TextFormField(
                        controller: _radio,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                        
                        decoration: const InputDecoration(labelText: 'Radio (m)'),
                        validator: (v) => _number(v, 1, 10000))),
                gap,
                Expanded(
                    child: TextFormField(
                        controller: _prioridad,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                         decoration: const InputDecoration(labelText: 'Prioridad'))),
                gap,
                Expanded(
                    child: TextFormField(
                        controller: _orden,
                        keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
                         decoration: const InputDecoration(labelText: 'Orden en la ruta'))),
              ]),
              gap,
              Row(children: [
                Expanded(
                    child: TextFormField(
                        controller: _categoria, decoration: const InputDecoration(labelText: 'Categoría'))),
                gap,
                Expanded(
                  child: DropdownButtonFormField<String>(
            isExpanded: true,
                    initialValue: iconChoices.any((c) => c.$1 == w.icono) ? w.icono : 'generico',
                    decoration: const InputDecoration(labelText: 'Ícono en roadbook'),
                    items: [for (final (v, l) in iconChoices) DropdownMenuItem(value: v, child: Text(l))],
                    onChanged: (v) => w.icono = v ?? 'generico',
                  ),
                ),
              ]),
              gap,
              Row(children: [
                Expanded(child: _media('Imagen', 'images', w.imagen, (v) => w.imagen = v)),
                gap,
                Expanded(child: _media('Audio', 'audio', w.audio, (v) => w.audio = v)),
              ]),
              gap,
              TextFormField(
                controller: _descripcion,
                decoration: const InputDecoration(labelText: 'Descripción (texto de la nota)'),
                maxLines: 2,
              ),
              gap,
              Row(children: [
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Activo'),
                    value: w.activo,
                    onChanged: (v) => setState(() => w.activo = v),
                  ),
                ),
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Re-disparable'),
                    value: w.reTriggerable,
                    onChanged: (v) => setState(() => w.reTriggerable = v),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('guardar'), onPressed: _accept, child: const Text('Guardar')),
      ],
    );
  }
}
