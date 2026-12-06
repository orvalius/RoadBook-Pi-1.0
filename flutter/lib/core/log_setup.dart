/// Configuración del logging a consola y archivo (solo en la Pi/escritorio:
/// usa dart:io). La parte sin E/S está en log.dart y funciona también en web.
library;

import 'dart:async';
import 'dart:io';

import 'log.dart';

StreamSubscription<LogRecord>? _subscription;
IOSink? _fileSink;

/// Configura el logging global. [logFile] es opcional (ej: logs/roadbook.log).
void configureLogging({Level level = Level.INFO, String? logFile, bool console = true}) {
  Logger.root.level = level;
  _subscription?.cancel();
  _fileSink?.close();
  _fileSink = null;
  if (logFile != null) {
    try {
      final file = File(logFile)..parent.createSync(recursive: true);
      _fileSink = file.openWrite(mode: FileMode.append);
    } on FileSystemException catch (e) {
      stderr.writeln('No se pudo abrir el log $logFile: $e');
    }
  }
  _subscription = Logger.root.onRecord.listen((r) {
    LogBuffer.instance.add(r);
    final line = formatRecord(r);
    if (console) stdout.writeln(line);
    _fileSink?.writeln(line);
  });
}
