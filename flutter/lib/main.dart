/// RoadBook Pi 2.0 — punto de entrada.
///
/// La carpeta de la instalación (config.json, database/, resources/) se toma
/// de ROADBOOK_ROOT, o de la carpeta actual. SIGTERM (systemd) y SIGINT
/// cierran en orden: GPS, audio, mapa y por último la base de datos.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import 'app/app_controller.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';
import 'ui/widgets/on_screen_keyboard.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['ROADBOOK_ROOT'] ?? Directory.current.path;
  final app = AppController.boot(root);
  var closing = false;
  Future<void> close(ProcessSignal s) async {
    if (closing) return;
    closing = true;
    await app.shutdown();
    exit(0);
  }

  for (final s in [ProcessSignal.sigterm, ProcessSignal.sigint]) {
    try {
      s.watch().listen(close);
    } on SignalException {
      // Plataforma sin señales POSIX: no aplica.
    }
  }
  runApp(RoadBookApp(app: app));
}

class RoadBookApp extends StatelessWidget {
  const RoadBookApp({super.key, required this.app, this.screens});

  final AppController app;
  final List<ScreenSpec>? screens;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'RoadBook Pi',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        builder: (context, child) => ListenableBuilder(
          listenable: app,
          builder: (context, _) => OnScreenKeyboardHost(
            enabled: app.config.get<bool>('display.on_screen_keyboard', true)!,
            child: child ?? const SizedBox(),
          ),
        ),
        home: Shell(app: app, screens: screens ?? defaultScreens()),
      );
}
