import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nara_engine/nara_engine.dart';

import '../remote_tts.dart';
import '../srt.dart';

/// One generated clip shown in the history list.
class Clip {
  Clip({required this.speech, required this.text, required this.voice, DateTime? createdAt})
      : createdAt = createdAt ?? DateTime.now();

  final NaraSpeech speech;
  final String text;
  final String voice;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'path': speech.path,
        'durationMs': speech.durationMs,
        'elapsedMs': speech.elapsedMs,
        'phonemes': speech.phonemes,
        'peaks': speech.peaks,
        'text': text,
        'voice': voice,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Clip.fromJson(Map<String, dynamic> json) => Clip(
        speech: NaraSpeech.fromMap({
          'path': json['path'],
          'durationMs': json['durationMs'],
          'elapsedMs': json['elapsedMs'],
          'phonemes': json['phonemes'],
          'peaks': json['peaks'],
        }),
        text: json['text'] as String? ?? '',
        voice: json['voice'] as String? ?? '',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      );
}

class StudioState extends ChangeNotifier {
  StudioState() {
    _progressSub = NaraTts.downloadProgress.listen(_onProgress);
    _completeSub = NaraTts.playbackComplete.listen((_) => _stopTicker());
  }

  static const historyKey = 'history_v1';
  static const maxHistory = 30;

  static const samplePrompts = <String>[
    'မင်္ဂလာပါ။ ကျွန်တော်နာမည် ကျော်ဇင်ထွန်း ဖြစ်ပါတယ်။',
    'ဒီနေ့ ရန်ကုန်မှာ မိုးရွာနေတယ်။ မနက်ဖြန် နေသာလိမ့်မယ်။',
    'မြန်မာစာသားကို သဘာဝကျတဲ့ အသံအဖြစ် ပြောင်းလဲပေးပါတယ်။',
    'ဈေးမှာ သစ်သီးတွေ ဝယ်ခဲ့တယ်။ ၁၂၃၄၅ ကျပ် ကုန်တယ်။',
  ];

  List<NaraVoiceInfo> voices = const [];
  String? serverUrl;
  bool useServer = false;
  String? voice;
  String text = samplePrompts.first;
  double speed = 1.0;
  int threads = 4;

  bool booting = true;
  bool generating = false;
  bool playing = false;
  String? error;
  String? notice;

  NaraSpeech? current;
  final List<Clip> history = [];
  int historyIndex = 0;

  List<SrtCue> cues = const [];
  String? srtName;
  int srtDone = 0;
  bool srtRunning = false;

  double? downloadFraction;
  String? downloadingVoice;
  Timer? _ticker;
  int playheadMs = 0;

  StreamSubscription<NaraDownloadProgress>? _progressSub;
  StreamSubscription<void>? _completeSub;

  NaraVoiceInfo? get activeVoice {
    for (final v in voices) {
      if (v.id == voice) return v;
    }
    return null;
  }

  bool get ready => activeVoice?.ready ?? false;

  Future<void> boot() async {
    booting = true;
    notifyListeners();
    await _loadSettings();
    await _loadHistory();
    try {
      voices = await NaraTts.voices();
      final installed = voices.where((v) => v.ready).toList();
      voice = installed.isNotEmpty ? installed.first.id : voices.first.id;
      if (installed.isNotEmpty) {
        await NaraTts.initialize(voice: voice!, threads: threads);
      }
    } catch (e) {
      error = e.toString();
    }
    booting = false;
    notifyListeners();
    _reportLastExit();
  }

  Future<void> _reportLastExit() async {
    try {
      final diag = await NaraTts.diagnostics();
      final javaCrash = diag['javaCrash'] ?? 'none';
      if (javaCrash != 'none') {
        final first = javaCrash.split('\n').firstWhere(
              (line) => line.contains('Exception') || line.contains('Error'),
              orElse: () => javaCrash.split('\n').first,
            );
        notice = 'ပြီးခဲ့တဲ့ crash: $first — ⚙ Diagnostics မှာ stack ကြည့်ပါ';
        notifyListeners();
        return;
      }
      final exit = diag['lastExit'] ?? 'none';
      if (exit != 'none' && !exit.startsWith('unsupported')) {
        notice = 'ပြီးခဲ့တဲ့ run က ရပ်သွားခဲ့တယ်: $exit '
            '(${diag['lastExitWhen'] ?? ''}) — ⚙ Diagnostics မှာ အပြည့်အစုံ ကြည့်ပါ';
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> _loadSettings() async {
    try {
      final saved = await NaraTts.prefGet('server_url');
      if (saved != null && saved.isNotEmpty) serverUrl = saved;
      useServer = (await NaraTts.prefGet('use_server')) == '1';
    } catch (_) {}
  }

  Future<void> setServer(String url) async {
    serverUrl = url.trim();
    try {
      await NaraTts.prefSet('server_url', serverUrl ?? '');
    } catch (_) {}
    notifyListeners();
  }

  Future<void> setUseServer(bool value) async {
    useServer = value;
    try {
      await NaraTts.prefSet('use_server', value ? '1' : '0');
    } catch (_) {}
    notifyListeners();
  }

  Future<String> testServer() async {
    final url = serverUrl;
    if (url == null || url.isEmpty) throw StateError('server URL is empty');
    return RemoteTts.health(url);
  }

  void setText(String value) {
    text = value;
    notifyListeners();
  }

  void setSpeed(double value) {
    speed = value;
    notifyListeners();
  }

  void clearNotice() {
    notice = null;
    error = null;
    notifyListeners();
  }

  Future<void> selectVoice(String id) async {
    voice = id;
    error = null;
    notifyListeners();
    if (ready) {
      try {
        await NaraTts.initialize(voice: id, threads: threads);
      } catch (e) {
        error = e.toString();
        notifyListeners();
      }
    }
  }

  Future<void> downloadVoice(String id) async {
    downloadingVoice = id;
    downloadFraction = 0;
    error = null;
    notifyListeners();
    try {
      await NaraTts.download(id);
      voices = await NaraTts.voices();
      voice = id;
      await NaraTts.initialize(voice: id, threads: threads);
    } catch (e) {
      error = e.toString();
    }
    downloadingVoice = null;
    downloadFraction = null;
    notifyListeners();
  }

  Future<void> _ensureEngine() async {
    if (ready) return;
    final id = voice ?? (voices.isEmpty ? 'shoon' : voices.first.id);
    await NaraTts.download(id);
    voices = await NaraTts.voices();
    await NaraTts.initialize(voice: id, threads: threads);
    voice = id;
    downloadingVoice = null;
    downloadFraction = null;
    notifyListeners();
  }

  Future<void> generate() async {
    if (text.trim().isEmpty || generating) return;
    generating = true;
    error = null;
    notice = null;
    notifyListeners();
    try {
      final url = serverUrl;
      if (useServer && url != null && url.isNotEmpty) {
        try {
          final remote = await RemoteTts.synthesize(
            baseUrl: url,
            text: text.trim(),
            voice: voice ?? 'shoon',
            speed: speed,
          );
          await NaraTts.stop();
          playing = false;
          _addClip(Clip(
            speech: NaraSpeech(
              path: remote.path,
              durationMs: remote.durationMs,
              elapsedMs: 0,
              phonemes: 'server · ${Uri.parse(url).host}',
              peaks: remote.peaks,
            ),
            text: text.trim(),
            voice: voice ?? 'shoon',
          ));
          await NaraTts.play(remote.path);
          playing = true;
          _startTicker();
          generating = false;
          notifyListeners();
          return;
        } catch (e) {
          notice = 'Server မရပါ — on-device နဲ့ ပြန်ထုတ်မယ်';
          notifyListeners();
        }
      }
      await _ensureEngine();
      await NaraTts.stop();
      playing = false;
      final speech = await NaraTts.synthesize(text.trim(), speed: speed, voice: voice);
      _addClip(Clip(speech: speech, text: text.trim(), voice: voice ?? ''));
      await NaraTts.play(speech.path);
      playing = true;
      _startTicker();
    } catch (e) {
      error = _friendly(e);
    }
    generating = false;
    notifyListeners();
  }

  void _addClip(Clip clip) {
    current = clip.speech;
    history.insert(0, clip);
    if (history.length > maxHistory) history.removeLast();
    historyIndex = 0;
    playheadMs = 0;
    _saveHistory();
  }

  Future<void> generateFromCues(List<SrtCue> parsed, String name) async {
    if (parsed.isEmpty || srtRunning) return;
    srtRunning = true;
    srtDone = 0;
    error = null;
    notice = null;
    notifyListeners();
    try {
      await _ensureEngine();
      await NaraTts.stop();
      playing = false;
      final speeches = <NaraSpeech>[];
      final paths = <String>[];
      var skipped = 0;
      String? firstFailure;
      for (final cue in parsed) {
        // cues that are only punctuation/dots produce no phonemes: skip silently
        final speakable = RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(cue.text);
        if (!speakable) {
          skipped++;
          srtDone++;
          notifyListeners();
          continue;
        }
        try {
          final speech = await NaraTts.synthesize(cue.text, speed: speed, voice: voice);
          speeches.add(speech);
          paths.add(speech.path);
        } catch (e) {
          skipped++;
          firstFailure ??= '$e';
        }
        srtDone++;
        notifyListeners();
      }
      if (paths.isEmpty) {
        throw StateError(firstFailure ?? 'no cue could be synthesized');
      }
      const gapMs = 180;
      final merged = await NaraTts.concatWav(paths, gapMs: gapMs);
      final peaks = await NaraTts.peaksOf(merged);
      final totalMs = speeches.fold<int>(0, (sum, s) => sum + s.durationMs) +
          gapMs * (speeches.length - 1);
      final totalRender = speeches.fold<int>(0, (sum, s) => sum + s.elapsedMs);
      _addClip(Clip(
        speech: NaraSpeech(
          path: merged,
          durationMs: totalMs,
          elapsedMs: totalRender,
          phonemes: '${speeches.length} cues · SRT',
          peaks: peaks,
        ),
        text: 'SRT: $name (${speeches.length} cues)',
        voice: voice ?? '',
      ));
      cues = const [];
      srtName = null;
      await NaraTts.play(merged);
      playing = true;
      _startTicker();
      notice = skipped == 0
          ? 'SRT အသံဖိုင် ဖန်တီးပြီးပါပြီ'
          : 'SRT ပြီးပါပြီ — cue $skipped ခု ကျော်သွားတယ်'
              '${firstFailure == null ? '' : ' ($firstFailure)'}';
    } catch (e) {
      error = _friendly(e);
    }
    srtRunning = false;
    notifyListeners();
  }

  void setCues(List<SrtCue> parsed, String name) {
    cues = parsed;
    srtName = name;
    notifyListeners();
  }

  void clearCues() {
    cues = const [];
    srtName = null;
    notifyListeners();
  }

  /// Encodes the current clip to WAV or MP3 and copies it into Downloads.
  Future<String> exportCurrent({required bool mp3}) async {
    final clip = current;
    if (clip == null) throw StateError('nothing to export');
    final stamp = DateTime.now();
    final name = 'myanmar_tts_${stamp.year}${_two(stamp.month)}${_two(stamp.day)}_'
        '${_two(stamp.hour)}${_two(stamp.minute)}${_two(stamp.second)}';
    final path = mp3 ? await NaraTts.exportMp3(clip.path) : clip.path;
    final saved = await NaraTts.saveToDownloads(path, name: '$name.${mp3 ? 'mp3' : 'wav'}');
    notice = '${mp3 ? 'MP3' : 'WAV'} သိမ်းပြီးပါပြီ';
    notifyListeners();
    return saved;
  }

  String _two(int v) => v.toString().padLeft(2, '0');

  String _friendly(Object e) {
    final message = e.toString();
    if (message.contains('nara_oom') || message.contains('not enough memory')) {
      return 'မမ်မိုရီ မလုံလောက်ပါ။ စာသား အနည်းငယ် ခွဲပြီး ထုတ်ကြည့်ပါ။';
    }
    return message;
  }

  Future<void> togglePlayback() async {
    if (current == null) return;
    if (playing) {
      await NaraTts.pause();
      playing = false;
      _stopTicker();
    } else {
      await NaraTts.resume();
      playing = true;
      _startTicker();
    }
    notifyListeners();
  }

  Future<void> playClip(int index) async {
    if (index < 0 || index >= history.length) return;
    final clip = history[index];
    historyIndex = index;
    current = clip.speech;
    playheadMs = 0;
    notifyListeners();
    await NaraTts.play(clip.speech.path);
    playing = true;
    _startTicker();
    notifyListeners();
  }

  Future<void> deleteClip(int index) async {
    if (index < 0 || index >= history.length) return;
    history.removeAt(index);
    if (history.isEmpty) {
      current = null;
    } else if (index <= historyIndex) {
      historyIndex = 0;
      current = history.first.speech;
    }
    await _saveHistory();
    notifyListeners();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) async {
      final status = await NaraTts.status();
      playheadMs = status.positionMs;
      if (!status.playing && playheadMs >= status.durationMs) {
        _stopTicker();
        playing = false;
        notifyListeners();
        return;
      }
      notifyListeners();
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _onProgress(NaraDownloadProgress p) {
    downloadingVoice = p.voice;
    downloadFraction = p.fraction;
    notifyListeners();
  }

  double get progress {
    final total = current?.durationMs ?? 0;
    if (total <= 0) return 0;
    return (playheadMs / total).clamp(0.0, 1.0);
  }

  Future<void> _saveHistory() async {
    try {
      final payload = jsonEncode(history.map((c) => c.toJson()).toList());
      await NaraTts.prefSet(historyKey, payload);
    } catch (_) {}
  }

  Future<void> _loadHistory() async {
    try {
      final raw = await NaraTts.prefGet(historyKey);
      if (raw == null || raw.isEmpty) return;
      final list = (jsonDecode(raw) as List<dynamic>).cast<Map<String, dynamic>>();
      history
        ..clear()
        ..addAll(list.map(Clip.fromJson));
      if (history.isNotEmpty) current = history.first.speech;
    } catch (_) {}
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _progressSub?.cancel();
    _completeSub?.cancel();
    super.dispose();
  }
}
