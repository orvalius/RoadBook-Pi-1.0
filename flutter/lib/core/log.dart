/// Logging de la app: consola, archivo y un buffer en memoria para la
/// pantalla Logs. Sin dependencias de Flutter.
library;

import 'dart:async';
import 'dart:collection';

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

