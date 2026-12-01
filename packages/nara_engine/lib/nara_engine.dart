/// On-device Myanmar TTS (Nara Mini v1) for Flutter.
library;

import 'dart:async';

import 'package:flutter/services.dart';

/// A voice pack offered by the engine.
class NaraVoiceInfo {
  const NaraVoiceInfo({required this.id, required this.label, required this.ready});

  final String id;
  final String label;
  final bool ready;

  factory NaraVoiceInfo.fromMap(Map<Object?, Object?> map) => NaraVoiceInfo(
        id: map['id'] as String,
        label: map['label'] as String,
        ready: map['ready'] as bool? ?? false,
      );
}

/// Progress of a voice-pack download.
class NaraDownloadProgress {
  const NaraDownloadProgress({
    required this.voice,
    required this.file,
    required this.done,
    required this.total,
  });

  final String voice;
  final String file;
  final int done;
  final int total;

  double get fraction => total <= 0 ? 0 : (done / total).clamp(0.0, 1.0);

  factory NaraDownloadProgress.fromMap(Map<Object?, Object?> map) => NaraDownloadProgress(
        voice: map['voice'] as String? ?? '',
        file: map['file'] as String? ?? '',
        done: (map['done'] as num?)?.toInt() ?? 0,
        total: (map['total'] as num?)?.toInt() ?? 0,
      );
}

/// Result of one synthesis call.
class NaraSpeech {
  const NaraSpeech({
    required this.path,
    required this.durationMs,
    required this.elapsedMs,
    required this.phonemes,
    required this.peaks,
  });

  final String path;
  final int durationMs;
  final int elapsedMs;
  final String phonemes;
  final List<double> peaks;

  double get realtimeFactor => elapsedMs == 0 ? 0 : durationMs / elapsedMs;

  factory NaraSpeech.fromMap(Map<Object?, Object?> map) => NaraSpeech(
        path: map['path'] as String,
        durationMs: (map['durationMs'] as num).toInt(),
        elapsedMs: (map['elapsedMs'] as num).toInt(),
        phonemes: map['phonemes'] as String? ?? '',
        peaks: (map['peaks'] as List<Object?>? ?? const []).map((e) => (e as num).toDouble()).toList(),
      );
}

/// Playback state reported by the native player.
class NaraPlaybackStatus {
  const NaraPlaybackStatus({required this.playing, required this.positionMs, required this.durationMs});

  final bool playing;
  final int positionMs;
  final int durationMs;

  factory NaraPlaybackStatus.fromMap(Map<Object?, Object?> map) => NaraPlaybackStatus(
        playing: map['playing'] as bool? ?? false,
        positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      );
}

/// Entry point to the on-device engine.
class NaraTts {
  static const MethodChannel _channel = MethodChannel('dev.amkyaw.nara/tts');
  static final StreamController<NaraDownloadProgress> _progress =
      StreamController<NaraDownloadProgress>.broadcast();
  static final StreamController<void> _completed = StreamController<void>.broadcast();
  static bool _hooked = false;

  static void _hook() {
    if (_hooked) return;
    _hooked = true;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'downloadProgress':
          _progress.add(NaraDownloadProgress.fromMap(call.arguments as Map<Object?, Object?>));
        case 'playbackComplete':
          _completed.add(null);
      }
      return null;
    });
  }

  static Stream<NaraDownloadProgress> get downloadProgress {
    _hook();
    return _progress.stream;
  }

  static Stream<void> get playbackComplete {
    _hook();
    return _completed.stream;
  }

  static Future<List<NaraVoiceInfo>> voices() async {
    _hook();
    final raw = await _channel.invokeListMethod<Object?>('voices') ?? const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(NaraVoiceInfo.fromMap)
        .toList(growable: false);
  }

  static Future<bool> download(String voice) async {
    _hook();
    return await _channel.invokeMethod<bool>('download', {'voice': voice}) ?? false;
  }

  static Future<void> deleteVoice(String voice) =>
      _channel.invokeMethod<void>('deleteVoice', {'voice': voice});

  static Future<void> initialize({
    required String voice,
    int threads = 4,
    bool normalizeNumbers = true,
  }) =>
      _channel.invokeMethod<void>('initialize', {
        'voice': voice,
        'threads': threads,
        'normalizeNumbers': normalizeNumbers,
      });

  static Future<String> phonemes(String text) async =>
      await _channel.invokeMethod<String>('phonemes', {'text': text}) ?? '';

  static Future<NaraSpeech> synthesize(
    String text, {
    double speed = 1.0,
    String? voice,
  }) async {
    _hook();
    final map = await _channel.invokeMapMethod<Object?, Object?>('synthesize', {
      'text': text,
      'speed': speed,
      ?voice: voice,
    });
    if (map == null) throw StateError('synthesis returned no result');
    return NaraSpeech.fromMap(map);
  }

  static Future<void> play(String path) => _channel.invokeMethod<void>('play', {'path': path});

  static Future<void> pause() => _channel.invokeMethod<void>('pause');

  static Future<void> resume() => _channel.invokeMethod<void>('resume');

  static Future<void> stop() => _channel.invokeMethod<void>('stop');

  /// On-device state used by the diagnostics panel.
  static Future<Map<String, String>> diagnostics() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('diagnostics');
    return (map ?? const {}).map((k, v) => MapEntry(k.toString(), v.toString()));
  }

  /// Encodes a generated WAV to MP3 (128 kbps by default) and returns its path.
  static Future<String> exportMp3(String wavPath, {int bitRate = 128}) async {
    final path = await _channel.invokeMethod<String>('exportMp3', {
      'path': wavPath,
      'bitRate': bitRate,
    });
    if (path == null) throw StateError('mp3 export returned no path');
    return path;
  }

  /// Joins several WAV clips into one file with [gapMs] of silence between them.
  static Future<String> concatWav(List<String> paths, {int gapMs = 200}) async {
    final path = await _channel.invokeMethod<String>('concatWav', {
      'paths': paths,
      'gapMs': gapMs,
    });
    if (path == null) throw StateError('concat returned no path');
    return path;
  }

  /// Waveform peaks (0..1) of a generated WAV file.
  static Future<List<double>> peaksOf(String path) async {
    final raw = await _channel.invokeListMethod<Object?>('peaksOf', {'path': path}) ?? const [];
    return raw.map((e) => (e as num).toDouble()).toList();
  }

  /// Copies a generated file into the public Downloads folder.
  static Future<String> saveToDownloads(String path, {String? name}) async =>
      await _channel.invokeMethod<String>('saveToDownloads', {
        'path': path,
        if (name != null) 'name': name,
      }) ??
      path;

  static Future<String?> prefGet(String key) => _channel.invokeMethod<String>('prefGet', {'key': key});

  static Future<void> prefSet(String key, String value) =>
      _channel.invokeMethod<void>('prefSet', {'key': key, 'value': value});

  static Future<NaraPlaybackStatus> status() async {
    final map = await _channel.invokeMapMethod<Object?, Object?>('status');
    return NaraPlaybackStatus.fromMap(map ?? const {});
  }
}
