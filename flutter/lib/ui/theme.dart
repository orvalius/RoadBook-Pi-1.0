/// Paleta y tema de RoadBook Pi (misma estética que la 1.x: fondo oscuro
/// para leer al sol y de noche, naranja de rally para lo que importa ahora).
library;

import 'package:flutter/material.dart';

abstract final class RbColors {
  static const bg = Color(0xFF14181E);
  static const panel = Color(0xFF1C2128);
  static const box = Color(0xFF232935);
  static const edge = Color(0xFF2A3140);
  static const ink = Color(0xFFE8E6E1);
  static const muted = Color(0xFF8B93A1);
  static const dim = Color(0xFF4A5160);
  static const faint = Color(0xFF565D6B);
  static const hot = Color(0xFFFF8A00);
  static const hotDark = Color(0xFF6B4118);
  static const ok = Color(0xFF3FB950);
  static const danger = Color(0xFFE5534B);
}

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    fontFamily: 'DejaVu Sans',
    colorScheme: const ColorScheme.dark(
      primary: RbColors.hot,
      secondary: RbColors.hot,
      surface: RbColors.panel,
      error: RbColors.danger,
    ),
    scaffoldBackgroundColor: RbColors.bg,
    dividerColor: RbColors.edge,
    visualDensity: VisualDensity.compact,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: RbColors.ink, displayColor: RbColors.ink),
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      border: OutlineInputBorder(),
    ),
  );
}
