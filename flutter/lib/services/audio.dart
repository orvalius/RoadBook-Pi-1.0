/// Audio de RoadBook Pi 2.0.
///
/// Reproduce con un comando externo del sistema en vez de un plugin, porque
/// los plugins de audio de Flutter no están garantizados en flutter-pi.
/// Orden de preferencia: `gst-play-1.0` (WAV/MP3/OGG, con volumen),
/// `paplay` y `aplay` (WAV). Si ninguno existe, queda en modo silencioso.
library;

import 'dart:io';

import '../core/log.dart';

final _log = appLogger('audio');

typedef ProcessStarter = Future<Process> Function(String exe, List<String> args);

class AudioPlayerCommand {
  const AudioPlayerCommand(this.exe, this.args);
  final String exe;
  final List<String> Function(String path, double volume) args;
}

final List<AudioPlayerCommand> defaultPlayers = [
  AudioPlayerCommand('gst-play-1.0',
      (p, v) => ['--quiet', '--no-interactive', '--volume=${v.toStringAsFixed(2)}', p]),
  AudioPlayerCommand('paplay', (p, v) => ['--volume=${(v * 65536).round()}', p]),
  AudioPlayerCommand('aplay', (p, v) => ['-q', p]),
];

/// Busca el primer ejecutable disponible en el PATH.
String? which(String exe, {String? pathEnv}) {
  for (final dir in (pathEnv ?? Platform.environment['PATH'] ?? '').split(':')) {
    if (dir.isEmpty) continue;
    if (File('$dir/$exe').existsSync()) return '$dir/$exe';
  }
  return null;
}

class AudioManager {
  AudioManager({
    this.enabled = true,
    this.volume = 0.8,
    List<AudioPlayerCommand>? players,
    ProcessStarter? start,
    String? Function(String exe)? find,
  }) : _start = start ?? ((exe, args) => Process.start(exe, args)) {
    if (!enabled) return;
    final lookup = find ?? (e) => which(e);
    for (final p in players ?? defaultPlayers) {
      final path = lookup(p.exe);
      if (path != null) {
        _player = p;
        _exe = path;
        _log.info('Audio con ${p.exe}');
        break;
      }
    }
    if (_player == null) {
      _log.warning('No hay reproductor de audio (gst-play-1.0/paplay/aplay): modo silencioso');
    }
  }

  final bool enabled;
  double volume;
  final ProcessStarter _start;
  AudioPlayerCommand? _player;
  String? _exe;
  final _playing = <Process>{};

  bool get available => enabled && _player != null;
  String? get playerName => _player?.exe;

  Future<void> play(String path) async {
    if (!available) return;
    if (!File(path).existsSync()) {
      _log.severe('No existe el audio $path');
      return;
    }
    try {
      final proc = await _start(_exe!, _player!.args(path, volume));
      _playing.add(proc);
      _log.info('Reproduciendo audio: $path');
      proc.exitCode.then((_) => _playing.remove(proc));
    } on ProcessException catch (e) {
      _log.severe('Error reproduciendo $path: $e');
    }
  }

  void stopAll() {
    for (final p in _playing) {
      p.kill();
    }
    _playing.clear();
  }
}
