/// Editor de la secuencia de acciones de un waypoint.
///
/// Si la secuencia queda vacía, al alcanzar el waypoint se usa la secuencia
/// por defecto (imagen, audio, espera, ocultar, log), igual que en la 1.x.
library;

import 'package:flutter/material.dart';

import '../../app/app_controller.dart';
import '../../core/actions.dart';
import '../../core/models.dart';
import '../theme.dart';

class ActionSequenceDialog extends StatefulWidget {
  const ActionSequenceDialog({super.key, required this.app, required this.waypoint});
  final AppController app;
  final Waypoint waypoint;

  @override
  State<ActionSequenceDialog> createState() => _ActionSequenceDialogState();
}

class _ActionSequenceDialogState extends State<ActionSequenceDialog> {
  late final List<WaypointAction> _steps = widget.app.actions.listForWaypoint(widget.waypoint.id!);

  Future<void> _editStep([int? index]) async {
    final step = await showDialog<WaypointAction>(
      context: context,
      builder: (_) => _StepDialog(
        app: widget.app,
        waypointId: widget.waypoint.id!,
        step: index == null ? null : _steps[index],
      ),
    );
    if (step == null) return;
    setState(() {
      if (index == null) {
        _steps.add(step);
      } else {
        _steps[index] = step;
      }
    });
  }

  void _save() {
    widget.app.actions.replaceSequence(widget.waypoint.id!, _steps);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final preview = _steps.isEmpty ? widget.app.events.defaultActions(widget.waypoint) : null;
    return AlertDialog(
      title: Text('Secuencia: ${widget.waypoint.nombre}'),
      content: SizedBox(
        width: 560,
        height: 220,
        child: _steps.isEmpty
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Sin secuencia propia: se usa la de por defecto.',
                    style: TextStyle(color: RbColors.muted)),
                const SizedBox(height: 8),
                for (final a in preview!)
                  Text('• ${describeAction(a.tipo, a.payload)}', style: const TextStyle(color: RbColors.dim)),
              ])
            : ListView.builder(
                itemCount: _steps.length,
                itemBuilder: (_, i) => ListTile(
                  key: ObjectKey(_steps[i]),
                  contentPadding: EdgeInsets.zero,
                  title: Text('${i + 1}. ${describeAction(_steps[i].tipo, _steps[i].payload)}'),
                  onTap: () => _editStep(i),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: 'Subir',
                      icon: const Icon(Icons.arrow_upward),
                      onPressed: i == 0 ? null : () => setState(() => _steps.insert(i - 1, _steps.removeAt(i))),
                    ),
                    IconButton(
                      tooltip: 'Bajar',
                      icon: const Icon(Icons.arrow_downward),
                      onPressed: i == _steps.length - 1
                          ? null
                          : () => setState(() => _steps.insert(i + 1, _steps.removeAt(i))),
                    ),
                    IconButton(
                      tooltip: 'Quitar',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => setState(() => _steps.removeAt(i)),
                    ),
                  ]),
                ),
              ),
      ),
      actions: [
        TextButton.icon(onPressed: _editStep, icon: const Icon(Icons.add), label: const Text('Agregar paso')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
        FilledButton(key: const Key('guardar-secuencia'), onPressed: _save, child: const Text('Guardar')),
      ],
    );
  }
}

class _StepDialog extends StatefulWidget {
  const _StepDialog({required this.app, required this.waypointId, this.step});
  final AppController app;
  final int waypointId;
  final WaypointAction? step;

  @override
  State<_StepDialog> createState() => _StepDialogState();
}

class _StepDialogState extends State<_StepDialog> {
  late ActionType _type = ActionType.fromValue(widget.step?.tipo ?? '') ?? ActionType.showImage;
  late final Map<String, Object?> _payload = {...?widget.step?.payload};
  late final _text = TextEditingController(
      text: '${_payload['message'] ?? _payload['seconds'] ?? ''}');

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Widget _fileField(String category) {
    final res = widget.app.resources;
    final rels = [for (final f in res.list(category)) res.toRelative(category, f)];
    final current = _payload['path'];
    return DropdownButtonFormField<String>(
            isExpanded: true,
      initialValue: rels.contains(current) ? current as String : null,
      decoration: const InputDecoration(labelText: 'Archivo de la biblioteca'),
      items: [for (final r in rels) DropdownMenuItem(value: r, child: Text(r.split('/').last))],
      onChanged: (v) => _payload['path'] = v,
    );
  }

  Widget _fields() => switch (_type) {
        ActionType.showImage => _fileField('images'),
        ActionType.playAudio => _fileField('audio'),
        ActionType.wait => TextField(
            controller: _text,
            decoration: const InputDecoration(labelText: 'Segundos'),
            keyboardType: TextInputType.number,
          ),
        ActionType.logEvent => TextField(controller: _text, decoration: const InputDecoration(labelText: 'Mensaje')),
        ActionType.runPlugin => DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: widget.app.plugins.names.contains(_payload['plugin_name'])
                ? _payload['plugin_name'] as String
                : null,
            decoration: const InputDecoration(labelText: 'Plugin'),
            items: [for (final n in widget.app.plugins.names) DropdownMenuItem(value: n, child: Text(n))],
            onChanged: (v) => _payload['plugin_name'] = v,
          ),
        ActionType.hideImage => const Text('Oculta la imagen que se esté mostrando.'),
      };

  void _accept() {
    final p = <String, Object?>{};
    switch (_type) {
      case ActionType.showImage || ActionType.playAudio:
        if (_payload['path'] == null) return;
        p['path'] = _payload['path'];
      case ActionType.wait:
        final s = double.tryParse(_text.text.replaceAll(',', '.'));
        if (s == null || s < 0) return;
        p['seconds'] = s;
      case ActionType.logEvent:
        p['message'] = _text.text;
      case ActionType.runPlugin:
        if (_payload['plugin_name'] == null) return;
        p['plugin_name'] = _payload['plugin_name'];
      case ActionType.hideImage:
        break;
    }
    Navigator.pop(context, WaypointAction(waypointId: widget.waypointId, orden: 0, tipo: _type.value, payload: p));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.step == null ? 'Nuevo paso' : 'Editar paso'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<ActionType>(
            isExpanded: true,
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Acción'),
              items: [for (final t in ActionType.values) DropdownMenuItem(value: t, child: Text(t.label))],
              onChanged: (t) => setState(() {
                _type = t ?? _type;
                _payload.clear();
                _text.clear();
              }),
            ),
            const SizedBox(height: 12),
            KeyedSubtree(key: ValueKey(_type), child: _fields()),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(key: const Key('aceptar-paso'), onPressed: _accept, child: const Text('Aceptar')),
        ],
      );
}
