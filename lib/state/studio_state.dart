import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:nara_engine/nara_engine.dart';

/// One generated clip shown in the history strip.
class Clip {
  Clip({required this.speech, required this.text, required this.voice});

  final NaraSpeech speech;
  final String text;
  final String voice;
}

/// Everything the studio screen renders.
class StudioState extends ChangeNotifier {
  StudioState() {
    _progressSub = NaraTts.downloadProgress.listen(_onProgress);
    _completeSub = NaraTts.playbackComplete.listen((_) => _stopTicker());
  }

  static const samplePrompts = <String>[
    'မင်္ဂလာပါ။ ကျွန်တော်နာမည် ကျော်ဇင်ထွန်း ဖြစ်ပါတယ်။',
    'ဒီနေ့ ရန်ကုန်မှာ မိုးရွာနေတယ်။ မနက်ဖြန် နေသာလိမ့်မယ်။',
    'မြန်မာစာသားကို သဘာဝကျတဲ့ အသံအဖြစ် ပြောင်းလဲပေးပါတယ်။',
    'ဈေးမှာ သစ်သီးတွေ ဝယ်ခဲ့တယ်။ ၁၂၃၄၅ ကျပ် ကုန်တယ်။',
  ];

  List<NaraVoiceInfo> voices = const [];
  String? voice;
  String text = samplePrompts.first;
  double speed = 1.0;
  int threads = 4;

  bool booting = true;
  bool generating = false;
  bool playing = false;
  String? error;

  NaraSpeech? current;
  final List<Clip> history = [];
  int historyIndex = 0;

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
  }

  void setText(String value) {
    text = value;
    notifyListeners();
  }

  void setSpeed(double value) {
    speed = value;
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

  Future<void> generate() async {
    if (text.trim().isEmpty || generating) return;
    generating = true;
    error = null;
    notifyListeners();
    try {
      if (!ready) {
        // no voice on disk yet: fetch it, then continue with the same tap
        final id = voice ?? (voices.isEmpty ? 'shoon' : voices.first.id);
        await NaraTts.download(id);
        voices = await NaraTts.voices();
        await NaraTts.initialize(voice: id, threads: threads);
        voice = id;
        downloadingVoice = null;
        downloadFraction = null;
        notifyListeners();
      }
      await NaraTts.stop();
      playing = false;
      final speech = await NaraTts.synthesize(text.trim(), speed: speed, voice: voice);
      current = speech;
      history.insert(0, Clip(speech: speech, text: text.trim(), voice: voice!));
      if (history.length > 12) history.removeLast();
      historyIndex = 0;
      playheadMs = 0;
      await NaraTts.play(speech.path);
      playing = true;
      _startTicker();
    } catch (e) {
      error = e.toString();
    }
    generating = false;
    notifyListeners();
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

  void playHistory(int index) async {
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

  @override
  void dispose() {
    _ticker?.cancel();
    _progressSub?.cancel();
    _completeSub?.cancel();
    super.dispose();
  }
}
