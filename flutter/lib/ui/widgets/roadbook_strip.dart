/// Tira de roadbook: la secuencia de notas de la ruta, en vivo.
///
/// Arriba, una tarjeta grande con la próxima curva y cuánto falta. Debajo,
/// cada nota con su tulipa, distancias total/parcial y texto; la actual
/// resaltada con su barra de progreso, las pasadas atenuadas y auto-scroll
/// para que la actual siempre quede a la vista.
library;

import 'package:flutter/material.dart';

import '../../core/roadbook_engine.dart';
import '../format.dart';
import '../theme.dart';
import 'tulip.dart';

const iconMap = <String, String>{
  'curva_izq': '↰',
  'curva_der': '↱',
  'peligro': '⚠',
  'vado': '≈',
  'recta': '↑',
  'largada': '⚑',
  'llegada': '⚑',
  'stop': '■',
  'fuente': '⛁',
  'generico': '●',
};

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String turnCaption(RoadbookEntry e) {
  final icono = e.waypoint.icono;
  final prefix = icono == 'generico' ? '' : '${iconMap[icono] ?? ''} ';
  final g = e.giro;
  if (g == null) return '$prefix${_cap(e.endKind)}';
  return g.severidad.isNotEmpty ? '$prefix${g.texto} · ${g.severidad}' : '$prefix${g.texto}';
}

class NextTurnCard extends StatelessWidget {
  const NextTurnCard({super.key, required this.entry, this.distanceM});

  final RoadbookEntry entry;
  final double? distanceM;

  @override
  Widget build(BuildContext context) {
    final g = entry.giro;
    final parts = [
      if (g != null && g.severidad.isNotEmpty) g.severidad,
      if (distanceM != null) 'en ${formatDistance(distanceM!)}',
    ];
    return Container(
      key: const Key('nextTurn'),
      decoration: const BoxDecoration(
        color: RbColors.box,
        border: Border(bottom: BorderSide(color: RbColors.edge)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Tulip(turn: g, kind: entry.endKind, size: 64, tone: TulipTone.current),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(g == null ? _cap(entry.endKind) : g.texto,
                style: const TextStyle(color: RbColors.hot, fontSize: 22, fontWeight: FontWeight.w700)),
            if (parts.isNotEmpty)
              Text(parts.join(' · '),
                  style: const TextStyle(color: RbColors.ink, fontSize: 15, fontWeight: FontWeight.w600)),
            Text(entry.waypoint.nombre,
                style: const TextStyle(color: RbColors.muted, fontSize: 11.5), maxLines: 2),
          ]),
        ),
      ]),
    );
  }
}

class RoadbookRow extends StatelessWidget {
  const RoadbookRow({super.key, required this.entry, required this.tone, this.progress = 0});

  final RoadbookEntry entry;
  final TulipTone tone;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final current = tone == TulipTone.current;
    final color = switch (tone) {
      TulipTone.current => RbColors.hot,
      TulipTone.passed => RbColors.dim,
      TulipTone.upcoming => RbColors.ink,
    };
    final textColor = tone == TulipTone.passed ? RbColors.dim : RbColors.ink;
    return Container(
      decoration: BoxDecoration(
        color: current ? RbColors.hot.withValues(alpha: 0.14) : null,
        border: Border(
          left: BorderSide(color: current ? RbColors.hot : Colors.transparent, width: 3),
          bottom: const BorderSide(color: RbColors.edge),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(9, 8, 12, 6),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Tulip(turn: entry.giro, kind: entry.endKind, tone: tone),
          const SizedBox(width: 10),
          SizedBox(
            width: 56,
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(formatKm(entry.distanciaTotalM),
                  style: TextStyle(
                      color: current ? RbColors.hot : textColor,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'monospace',
                      fontSize: 12)),
              Text(formatKm(entry.distanciaParcialM),
                  style: const TextStyle(color: RbColors.muted, fontSize: 10, fontFamily: 'monospace')),
            ]),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(turnCaption(entry), style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
              Text(
                (entry.waypoint.descripcion?.isNotEmpty ?? false) ? entry.waypoint.descripcion! : entry.waypoint.nombre,
                style: TextStyle(
                    color: textColor, fontSize: 12.5, fontWeight: current ? FontWeight.w600 : FontWeight.normal),
              ),
            ]),
          ),
        ]),
        if (current) ...[
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            minHeight: 3,
            color: RbColors.hot,
            backgroundColor: RbColors.hotDark,
          ),
        ],
      ]),
    );
  }
}

class RoadbookStrip extends StatefulWidget {
  const RoadbookStrip({super.key, required this.entries, this.state});

  final List<RoadbookEntry> entries;
  final RoadbookState? state;

  @override
  State<RoadbookStrip> createState() => _RoadbookStripState();
}

class _RoadbookStripState extends State<RoadbookStrip> {
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  int? _lastCurrent;

  GlobalKey _keyFor(int i) => _keys.putIfAbsent(i, GlobalKey.new);

  @override
  void didUpdateWidget(RoadbookStrip old) {
    super.didUpdateWidget(old);
    final cur = widget.state?.currentIndex;
    if (cur != null && cur != _lastCurrent) {
      _lastCurrent = cur;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensureVisible(cur));
    }
  }

  void _ensureVisible(int index) {
    final ctx = _keys[index]?.currentContext;
    if (ctx == null || !mounted) return;
    Scrollable.ensureVisible(ctx, alignment: 0.15, duration: const Duration(milliseconds: 300));
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.state;
    final entries = widget.entries;
    final current = st?.currentIndex ?? 0;
    return ColoredBox(
      color: RbColors.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: RbColors.edge))),
          child: const Text('ROADBOOK', style: TextStyle(color: RbColors.muted, fontSize: 11, letterSpacing: 2)),
        ),
        if (entries.isNotEmpty && current < entries.length)
          NextTurnCard(entry: entries[current], distanceM: st?.distanceToNextM),
        Expanded(
          child: entries.isEmpty
              ? const Center(
                  child: Text('Sin ruta de roadbook activa', style: TextStyle(color: RbColors.faint, fontSize: 12)))
              : SingleChildScrollView(
                  controller: _scroll,
                  child: Column(children: [
                    for (final (i, e) in entries.indexed)
                      RoadbookRow(
                        key: _keyFor(i),
                        entry: e,
                        tone: st == null
                            ? TulipTone.upcoming
                            : i < current
                                ? TulipTone.passed
                                : i == current
                                    ? TulipTone.current
                                    : TulipTone.upcoming,
                        progress: i == current ? (st?.progressFraction ?? 0) : 0,
                      ),
                  ]),
                ),
        ),
      ]),
    );
  }
}
