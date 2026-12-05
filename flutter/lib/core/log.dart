/// Logging de la app: consola, archivo y un buffer en memoria para la
/// pantalla Logs. Sin dependencias de Flutter.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:logging/logging.dart';

export 'package:logging/logging.dart' show Level, Logger, LogRecord;

Logger appLogger(String name) => Logger('roadbook.$name');

/// Últimos registros de log, para mostrarlos en la pantalla Logs.
class LogBuffer {
  LogBuffer._();
  static final LogBuffer instance = LogBuffer._();

  static const int capacity = 500;
  final _records = ListQueue<LogRecord>();
  final _controller = StreamController<LogRecord>.broadcast();

  List<LogRecord> get records => List.unmodifiable(_records);
  Stream<LogRecord> get stream => _controller.stream;

  void add(LogRecord record) {
    _records.add(record);
    while (_records.length > capacity) {
      _records.removeFirst();
    }
    _controller.add(record);
  }

  void clear() => _records.clear();
}

String formatRecord(LogRecord r) {
  final t = r.time.toIso8601String().substring(11, 19);
  final name = r.loggerName.replaceFirst('roadbook.', '');
  final error = r.error != null ? ' | ${r.error}' : '';
  return '$t | ${r.level.name.padRight(7)} | $name | ${r.message}$error';
}

StreamSubscription<LogRecord>? _subscription;
IOSink? _fileSink;

/// Configura el logging global. [logFile] es opcional (ej: logs/roadbook.log).
void configureLogging({Level level = Level.INFO, String? logFile, bool console = true}) {
  hierarchicalLoggingEnabled = false;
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
