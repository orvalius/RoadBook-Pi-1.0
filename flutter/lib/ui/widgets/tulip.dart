/// Tulipa: el pictograma de giro de los libros de ruta de rally.
///
/// Se lee "desde abajo": un punto donde está el vehículo, una línea que sube
/// hasta el cruce y una flecha que sale con el ángulo real del giro (derecha
/// = sentido horario). Misma geometría que la 1.x: la salida es curva, y
/// pasados los 90° se corre hacia el lado del giro para no pisar la entrada.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/turns.dart';
import '../theme.dart';

enum TulipTone { current, passed, upcoming }

class Tulip extends StatelessWidget {
  const Tulip({super.key, this.turn, this.kind = 'largada', this.size = 40, this.tone = TulipTone.upcoming});

  final Turn? turn;

  /// Qué dibujar sin giro: 'largada' (flecha recta) o 'llegada' (barra).
  final String kind;
  final double size;
  final TulipTone tone;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: TulipPainter(turn: turn, kind: kind, tone: tone)),
      );
}

class TulipPainter extends CustomPainter {
  TulipPainter({this.turn, this.kind = 'largada', this.tone = TulipTone.upcoming});

  final Turn? turn;
  final String kind;
  final TulipTone tone;

  Color get accent => switch (tone) {
        TulipTone.current => RbColors.hot,
        TulipTone.passed => RbColors.dim,
        TulipTone.upcoming => RbColors.ink,
      };

  /// Punta de la flecha de salida (expuesta para tests).
  static Offset exitTip(double angulo, double size) {
    final center = Offset(size / 2, size * 0.47);
    final arm = size * 0.36;
    final rad = angulo * math.pi / 180;
    final side = (rad < 0 ? -1 : 1) * math.max(0.0, angulo.abs() - 90) / 90;
    return Offset(center.dx + arm * math.sin(rad) + arm * 0.55 * side, center.dy - arm * math.cos(rad));
  }

  Paint _pen(Color c, double w) => Paint()
    ..color = c
    ..strokeWidth = w
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size sz) {
    final size = math.min(sz.width, sz.height);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0.5, 0.5, size - 1, size - 1), Radius.circular(size * 0.2)),
      Paint()..color = RbColors.box,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(0.5, 0.5, size - 1, size - 1), Radius.circular(size * 0.2)),
      _pen(RbColors.edge, 1),
    );
    final center = Offset(size / 2, size * 0.47);
    final origin = Offset(size / 2, size * 0.88);
    final arm = size * 0.36;
    final stroke = math.max(2.0, size * 0.075);
    // La entrada va más fina y apagada que la salida: en una horquilla la
    // flecha vuelve al lado de la entrada y deben distinguirse.
    final muted = tone == TulipTone.passed ? RbColors.dim : RbColors.muted;

    final t = turn;
    if (t == null && kind == 'llegada') {
      canvas.drawLine(origin, Offset(size / 2, size * 0.3), _pen(muted, stroke));
      canvas.drawLine(Offset(size * 0.3, size * 0.25), Offset(size * 0.7, size * 0.25), _pen(accent, stroke * 1.4));
      return;
    }
    canvas.drawCircle(origin, stroke * 0.9, Paint()..color = muted);
    if (t == null) {
      final tip = Offset(size / 2, size * 0.18);
      canvas.drawLine(origin, tip, _pen(accent, stroke));
      _arrowHead(canvas, tip, 0, size);
      return;
    }
    canvas.drawLine(origin, center, _pen(muted, stroke * 0.7));
    final rad = t.angulo * math.pi / 180;
    final tip = exitTip(t.angulo, size);
    // Punto de control a mitad del giro: abre la curva hacia el lado del giro.
    final half = rad / 2;
    final control = Offset(center.dx + arm * 0.75 * math.sin(half), center.dy - arm * 0.75 * math.cos(half));
    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..quadraticBezierTo(control.dx, control.dy, tip.dx, tip.dy);
    canvas.drawPath(path, _pen(accent, stroke * 1.15));
    final endAngle = math.atan2(tip.dx - control.dx, control.dy - tip.dy) * 180 / math.pi;
    _arrowHead(canvas, tip, endAngle, size);
  }

  void _arrowHead(Canvas canvas, Offset tip, double angle, double size) {
    final head = size * 0.16;
    final rad = angle * math.pi / 180;
    final back = Offset(tip.dx - head * math.sin(rad), tip.dy + head * math.cos(rad));
    final perp = Offset(math.cos(rad) * head * 0.55, math.sin(rad) * head * 0.55);
    canvas.drawPath(
      Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(back.dx + perp.dx, back.dy + perp.dy)
        ..lineTo(back.dx - perp.dx, back.dy - perp.dy)
        ..close(),
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(TulipPainter old) =>
      old.turn?.angulo != turn?.angulo || old.kind != kind || old.tone != tone;
}
