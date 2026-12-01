import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

/// Result of a remote synthesis (WAV downloaded from the API).
class RemoteSpeech {
  const RemoteSpeech({required this.path, required this.durationMs, required this.peaks});

  final String path;
  final int durationMs;
  final List<double> peaks;
}

/// Talks to a Myanmar TTS server (`/v1/audio/speech`).
class RemoteTts {
  static Future<String> health(String baseUrl) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(Uri.parse('${_clean(baseUrl)}/health'));
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}: $body');
      }
      return body;
    } finally {
      client.close(force: true);
    }
  }

  static Future<RemoteSpeech> synthesize({
    required String baseUrl,
    required String text,
    required String voice,
    double speed = 1.0,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    try {
      final request = await client.postUrl(Uri.parse('${_clean(baseUrl)}/v1/audio/speech'));
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode({'input': text, 'voice': voice, 'speed': speed}));
      final response = await request.close();
      if (response.statusCode != 200) {
        final body = await response.transform(utf8.decoder).join();
        throw HttpException('HTTP ${response.statusCode}: ${body.length > 200 ? body.substring(0, 200) : body}');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      if (bytes.length < 1000) throw const HttpException('server returned no audio');
      final wav = _WavInfo.parse(bytes);
      final file = File(
        '${Directory.systemTemp.path}/remote_${DateTime.now().millisecondsSinceEpoch}.wav',
      );
      await file.writeAsBytes(bytes, flush: true);
      return RemoteSpeech(path: file.path, durationMs: wav.durationMs, peaks: wav.peaks);
    } finally {
      client.close(force: true);
    }
  }

  static String _clean(String baseUrl) {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    return url;
  }
}

class _WavInfo {
  _WavInfo(this.durationMs, this.peaks);

  final int durationMs;
  final List<double> peaks;

  static _WavInfo parse(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    var offset = 12;
    var rate = 24000;
    var channels = 1;
    var bits = 16;
    var dataStart = -1;
    var dataLength = 0;
    while (offset + 8 <= bytes.length) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final size = data.getUint32(offset + 4, Endian.little);
      if (id == 'fmt ') {
        channels = data.getUint16(offset + 10, Endian.little);
        rate = data.getUint32(offset + 12, Endian.little);
        bits = data.getUint16(offset + 22, Endian.little);
      } else if (id == 'data') {
        dataStart = offset + 8;
        dataLength = size.clamp(0, bytes.length - dataStart);
        break;
      }
      offset += 8 + size + (size.isOdd ? 1 : 0);
    }
    if (dataStart < 0 || rate <= 0) return _WavInfo(0, const []);
    final frameBytes = (bits ~/ 8) * channels;
    final frames = frameBytes == 0 ? 0 : dataLength ~/ frameBytes;
    final durationMs = frames * 1000 ~/ rate;
    const buckets = 160;
    final peaks = List<double>.filled(buckets, 0);
    if (frames > 0) {
      final step = (frames / buckets).ceil().clamp(1, frames);
      for (var b = 0; b < buckets; b++) {
        var peak = 0;
        final start = b * step;
        final end = (start + step).clamp(0, frames);
        for (var i = start; i < end; i++) {
          final value = data.getInt16(dataStart + i * frameBytes, Endian.little).abs();
          if (value > peak) peak = value;
        }
        peaks[b] = peak / 32768.0;
      }
    }
    return _WavInfo(durationMs, peaks);
  }
}
