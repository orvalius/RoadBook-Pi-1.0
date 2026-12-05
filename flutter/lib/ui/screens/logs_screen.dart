/// Logs en vivo (los últimos 500 registros), con filtro de nivel.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/log.dart';
import '../theme.dart';

class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  late final StreamSubscription<LogRecord> _sub;
  final _scroll = ScrollController();
  Level _min = Level.INFO;
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _sub = LogBuffer.instance.stream.listen((_) {
      if (!mounted) return;
      setState(() {});
      if (_follow) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    _scroll.dispose();
    super.dispose();
  }

  Color _color(Level l) => l >= Level.SEVERE
      ? RbColors.danger
      : l >= Level.WARNING
          ? RbColors.hot
          : RbColors.ink;

  @override
  Widget build(BuildContext context) {
    final records = LogBuffer.instance.records.where((r) => r.level >= _min).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(children: [
          SegmentedButton<Level>(
            segments: const [
              ButtonSegment(value: Level.INFO, label: Text('Todo')),
              ButtonSegment(value: Level.WARNING, label: Text('Avisos')),
              ButtonSegment(value: Level.SEVERE, label: Text('Errores')),
            ],
            selected: {_min},
            onSelectionChanged: (s) => setState(() => _min = s.first),
          ),
          const Spacer(),
          FilterChip(
            label: const Text('Seguir'),
            selected: _follow,
            onSelected: (v) => setState(() => _follow = v),
          ),
          const SizedBox(width: 6),
          OutlinedButton(
            onPressed: () => setState(LogBuffer.instance.clear),
            child: const Text('Limpiar'),
          ),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: records.isEmpty
            ? const Center(child: Text('Sin registros', style: TextStyle(color: RbColors.muted)))
            : ListView.builder(
                controller: _scroll,
                itemCount: records.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
                  child: Text(
                    formatRecord(records[i]),
                    style: TextStyle(color: _color(records[i].level), fontFamily: 'monospace', fontSize: 11.5),
                  ),
                ),
              ),
      ),
    ]);
  }
}
