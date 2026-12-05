/// Ventana principal: barra lateral con las 6 pantallas (pensada para la
/// pantalla táctil de 800×480 de la Pi).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../app/app_controller.dart';
import 'screens/navigation_screen.dart';
import 'theme.dart';

typedef ScreenBuilder = Widget Function(AppController app);

class ScreenSpec {
  const ScreenSpec(this.label, this.icon, this.builder);
  final String label;
  final IconData icon;
  final ScreenBuilder builder;
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.app, required this.screens});

  final AppController app;
  final List<ScreenSpec> screens;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;
  late final StreamSubscription<int> _requests;

  @override
  void initState() {
    super.initState();
    _requests = widget.app.screenRequests.stream.listen((i) => setState(() => _index = i));
  }

  @override
  void dispose() {
    _requests.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(children: [
        Container(
          width: 64,
          color: RbColors.panel,
          child: Column(children: [
            for (final (i, s) in widget.screens.indexed)
              _SideButton(
                spec: s,
                selected: i == _index,
                onTap: () => setState(() => _index = i),
              ),
          ]),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: IndexedStack(
            index: _index,
            children: [for (final s in widget.screens) s.builder(widget.app)],
          ),
        ),
      ]),
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({required this.spec, required this.selected, required this.onTap});
  final ScreenSpec spec;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? RbColors.hot : RbColors.muted;
    return InkWell(
      onTap: onTap,
      child: Container(
        height: 72,
        decoration: BoxDecoration(
          color: selected ? RbColors.hot.withValues(alpha: 0.12) : null,
          border: Border(left: BorderSide(color: selected ? RbColors.hot : Colors.transparent, width: 3)),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(spec.icon, color: color, size: 26),
          const SizedBox(height: 3),
          Text(spec.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(color: color, fontSize: 9.5, height: 1.1)),
        ]),
      ),
    );
  }
}

/// Pantallas de la versión 2.0, en el mismo orden que la 1.x.
List<ScreenSpec> defaultScreens() => [
      ScreenSpec('Navegación', Icons.navigation, (a) => NavigationScreen(app: a)),
      ScreenSpec('Waypoints', Icons.place, (a) => const _Pending('Waypoints')),
      ScreenSpec('Biblioteca', Icons.photo_library, (a) => const _Pending('Biblioteca')),
      ScreenSpec('Mapas y ruta', Icons.map, (a) => const _Pending('Mapas y ruta')),
      ScreenSpec('Configuración', Icons.settings, (a) => const _Pending('Configuración')),
      ScreenSpec('Logs', Icons.article, (a) => const _Pending('Logs')),
    ];

class _Pending extends StatelessWidget {
  const _Pending(this.name);
  final String name;
  @override
  Widget build(BuildContext context) =>
      Center(child: Text('$name: en construcción', style: const TextStyle(color: RbColors.muted)));
}
