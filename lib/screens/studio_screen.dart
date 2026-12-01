import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../srt.dart';
import '../state/studio_state.dart';
import '../theme.dart';
import '../widgets/model_sheet.dart';
import '../widgets/voice_chip.dart';
import '../widgets/waveform.dart';
import 'about_screen.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final _state = StudioState();
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.text = _state.text;
    _state.boot();
  }

  @override
  void dispose() {
    _controller.dispose();
    _state.dispose();
    super.dispose();
  }

  Future<void> _pickSrt() async {
    try {
      final picked = await FilePickerPlatform.instance.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['srt', 'txt'],
      );
      if (picked.isEmpty) return;
      final file = picked.first;
      final bytes = await file.xFile.readAsBytes();
      final cues = parseSrt(utf8.decode(bytes, allowMalformed: true));
      if (cues.isEmpty) {
        _snack('SRT ဖိုင်ထဲမှာ စာသား မတွေ့ပါ');
        return;
      }
      _state.setCues(cues, file.name);
    } catch (e) {
      _snack('SRT ဖတ်မရပါ: $e');
    }
  }

  Future<void> _export({required bool mp3}) async {
    try {
      final saved = await _state.exportCurrent(mp3: mp3);
      _snack('${mp3 ? 'MP3' : 'WAV'} သိမ်းပြီး: $saved');
    } catch (e) {
      _snack('သိမ်းမရပါ: $e');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5)),
        backgroundColor: StudioColors.surfaceHigh,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          const _StageBackground(),
          SafeArea(
            child: AnimatedBuilder(
              animation: _state,
              builder: (context, _) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    const SizedBox(height: 20),
                    const SectionLabel('Voice'),
                    const SizedBox(height: 10),
                    _voiceStrip(),
                    const SizedBox(height: 18),
                    _composer(),
                    const SizedBox(height: 14),
                    _srtCard(),
                    const SizedBox(height: 14),
                    _generateButton(),
                    if (_state.error != null) ...[
                      const SizedBox(height: 12),
                      _banner(_state.error!, const Color(0xFF2A1218), const Color(0xFF7F1D3A),
                          const Color(0xFFFB7185), Icons.error_outline_rounded),
                    ],
                    if (_state.notice != null) ...[
                      const SizedBox(height: 12),
                      _banner(_state.notice!, const Color(0xFF10251C), const Color(0xFF1F6B4A),
                          const Color(0xFF34D399), Icons.check_circle_outline_rounded),
                    ],
                    const SizedBox(height: 18),
                    _outputCard(),
                    if (_state.history.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      SectionLabel('History',
                          trailing: Text('${_state.history.length}',
                              style: const TextStyle(fontSize: 11, color: StudioColors.muted))),
                      const SizedBox(height: 10),
                      _historyList(),
                    ],
                    const SizedBox(height: 24),
                    _footer(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          height: 42,
          width: 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: StudioColors.primaryGradient,
            borderRadius: BorderRadius.circular(13),
            boxShadow: [BoxShadow(color: StudioColors.violet.withValues(alpha: 0.45), blurRadius: 18)],
          ),
          child: const Icon(Icons.graphic_eq_rounded, size: 22, color: Color(0xFF07070C)),
        ),
        const SizedBox(width: 11),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Myanmar TTS App',
                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, letterSpacing: 0.2)),
            Text('ဖုန်းပေါ်မှာတင် အသံထုတ် · 24 kHz',
                style: TextStyle(fontSize: 11, color: StudioColors.muted)),
          ],
        ),
        const Spacer(),
        IconButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const AboutScreen()),
          ),
          icon: const Icon(Icons.info_outline_rounded, size: 20),
          style: IconButton.styleFrom(
            backgroundColor: StudioColors.surface,
            side: const BorderSide(color: StudioColors.stroke),
          ),
        ),
        const SizedBox(width: 6),
        IconButton(
          onPressed: () => showModelSheet(context, _state),
          icon: const Icon(Icons.tune_rounded, size: 20),
          style: IconButton.styleFrom(
            backgroundColor: StudioColors.surface,
            side: const BorderSide(color: StudioColors.stroke),
          ),
        ),
      ],
    );
  }

  Widget _voiceStrip() {
    if (_state.voices.isEmpty) {
      return const SizedBox(height: 118, child: Center(child: CircularProgressIndicator(strokeWidth: 2)));
    }
    return SizedBox(
      height: 124,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _state.voices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final voice = _state.voices[index];
          return VoiceChip(
            voice: voice,
            selected: voice.id == _state.voice,
            onTap: () {
              if (voice.ready) {
                _state.selectVoice(voice.id);
              } else {
                _state.downloadVoice(voice.id);
              }
            },
          );
        },
      ),
    );
  }

  Widget _composer() {
    return StudioCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
            'Text to speech',
            trailing: Text('${_controller.text.characters.length} chars',
                style: const TextStyle(fontSize: 11, color: StudioColors.muted)),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _controller,
            onChanged: _state.setText,
            minLines: 4,
            maxLines: 9,
            style: const TextStyle(fontSize: 15.5, height: 1.65),
            cursorColor: StudioColors.cyan,
            decoration: const InputDecoration(
              border: InputBorder.none,
              hintText: 'မြန်မာစာသား ဒါမှမဟုတ် English text ရိုက်ထည့်ပါ…',
              hintStyle: TextStyle(color: StudioColors.muted, fontSize: 14),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (var i = 0; i < StudioState.samplePrompts.length; i++)
                ActionChip(
                  label: Text('sample ${i + 1}'),
                  labelStyle: const TextStyle(fontSize: 11, color: StudioColors.muted),
                  backgroundColor: StudioColors.surfaceHigh,
                  side: const BorderSide(color: StudioColors.stroke),
                  onPressed: () {
                    _controller.text = StudioState.samplePrompts[i];
                    _state.setText(_controller.text);
                  },
                ),
            ],
          ),
          const Divider(color: StudioColors.stroke, height: 22),
          Row(
            children: [
              const Icon(Icons.speed_rounded, size: 16, color: StudioColors.muted),
              const SizedBox(width: 8),
              const Text('Speed', style: TextStyle(fontSize: 12.5, color: StudioColors.muted)),
              Expanded(
                child: Slider(
                  value: _state.speed,
                  min: 0.6,
                  max: 1.6,
                  divisions: 10,
                  onChanged: _state.setSpeed,
                ),
              ),
              SizedBox(
                width: 42,
                child: Text('${_state.speed.toStringAsFixed(1)}×',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _srtCard() {
    final running = _state.srtRunning;
    final cues = _state.cues;
    return StudioCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
            'SRT စာတန်းထိုး',
            trailing: cues.isEmpty
                ? null
                : IconButton(
                    onPressed: running ? null : _state.clearCues,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    color: StudioColors.muted,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
          ),
          const SizedBox(height: 8),
          if (cues.isEmpty)
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '.srt ဖိုင် တင်ပြီး စာတန်းအားလုံးကို အသံဖိုင်တစ်ခုတည်း ထုတ်နိုင်တယ်။',
                    style: TextStyle(fontSize: 12, color: StudioColors.muted, height: 1.5),
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedButton.icon(
                  onPressed: running ? null : _pickSrt,
                  icon: const Icon(Icons.upload_file_rounded, size: 16),
                  label: const Text('Upload'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: StudioColors.cyan,
                    side: const BorderSide(color: StudioColors.stroke),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            )
          else ...[
            Text('${_state.srtName ?? 'file.srt'} · ${cues.length} cues',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (running) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: _state.srtDone / cues.length,
                  minHeight: 4,
                  backgroundColor: StudioColors.stroke,
                  valueColor: const AlwaysStoppedAnimation(StudioColors.cyan),
                ),
              ),
              const SizedBox(height: 6),
              Text('ထုတ်နေသည် ${_state.srtDone}/${cues.length}',
                  style: const TextStyle(fontSize: 11, color: StudioColors.muted)),
            ] else
              Row(
                children: [
                  Expanded(
                    child: Text(
                      cues.take(2).map((c) => c.text).join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: StudioColors.muted, height: 1.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: () => _state.generateFromCues(cues, _state.srtName ?? 'file.srt'),
                    style: FilledButton.styleFrom(
                      backgroundColor: StudioColors.surfaceHigh,
                      foregroundColor: StudioColors.cyan,
                      textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    child: const Text('ထုတ်မယ်'),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _generateButton() {
    final busy = _state.generating || _state.srtRunning;
    final enabled = !busy && _state.text.trim().isNotEmpty;
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: enabled
              ? StudioColors.primaryGradient
              : LinearGradient(colors: [
                  StudioColors.violet.withValues(alpha: 0.28),
                  StudioColors.cyan.withValues(alpha: 0.28),
                ]),
          borderRadius: BorderRadius.circular(18),
          boxShadow: enabled
              ? [BoxShadow(color: StudioColors.violet.withValues(alpha: 0.4), blurRadius: 26)]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: enabled ? _state.generate : null,
            child: Center(
              child: busy
                  ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4, color: Color(0xFF07070C)),
                    )
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 19, color: Color(0xFF07070C)),
                        SizedBox(width: 9),
                        Text('Generate speech',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF07070C))),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _outputCard() {
    final speech = _state.current;
    if (speech == null && !_state.generating) {
      return StudioCard(
        child: Column(
          children: [
            Icon(Icons.graphic_eq_rounded, size: 30, color: StudioColors.muted.withValues(alpha: 0.6)),
            const SizedBox(height: 8),
            const Text('အသံထုတ်ရန် Generate ကို နှိပ်ပါ',
                style: TextStyle(fontSize: 13, color: StudioColors.muted)),
          ],
        ),
      );
    }
    return StudioCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(
            'Output',
            trailing: PopupMenuButton<bool>(
              enabled: speech != null,
              icon: const Icon(Icons.download_rounded, size: 18, color: StudioColors.cyan),
              tooltip: 'Download',
              onSelected: (mp3) => _export(mp3: mp3),
              itemBuilder: (_) => const [
                PopupMenuItem(value: false, child: Text('Download WAV')),
                PopupMenuItem(value: true, child: Text('Download MP3')),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_state.generating && speech == null)
            const GeneratingBars()
          else if (speech != null)
            Waveform(peaks: speech.peaks, progress: _state.progress),
          const SizedBox(height: 12),
          if (speech != null)
            Row(
              children: [
                GestureDetector(
                  onTap: _state.togglePlayback,
                  child: Container(
                    height: 46,
                    width: 46,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: StudioColors.primaryGradient,
                    ),
                    child: Icon(
                      _state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: const Color(0xFF07070C),
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${(speech.durationMs / 1000).toStringAsFixed(2)} s · '
                        '${_state.activeVoice?.label ?? ''}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        speech.elapsedMs > 0 ? 'rendered in ${speech.elapsedMs} ms' : speech.phonemes,
                        style: const TextStyle(fontSize: 11.5, color: StudioColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: StudioColors.surface,
                      title: const Text('Phonemes', style: TextStyle(fontSize: 16)),
                      content: SingleChildScrollView(
                        child: Text(speech.phonemes,
                            style: const TextStyle(fontSize: 13, height: 1.7, color: StudioColors.cyan)),
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.text_fields_rounded, size: 18),
                  color: StudioColors.muted,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _historyList() {
    return Column(
      children: [
        for (var i = 0; i < _state.history.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GestureDetector(
              onTap: () => _state.playClip(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: i == _state.historyIndex ? StudioColors.surfaceHigh : StudioColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: i == _state.historyIndex ? StudioColors.violet : StudioColors.stroke),
                ),
                child: Row(
                  children: [
                    Icon(
                      i == _state.historyIndex && _state.playing
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_outline_rounded,
                      size: 22,
                      color: StudioColors.cyan,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_state.history[i].text,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Text(
                            '${_state.history[i].voice} · '
                            '${(_state.history[i].speech.durationMs / 1000).toStringAsFixed(1)}s',
                            style: const TextStyle(fontSize: 10.5, color: StudioColors.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => _state.deleteClip(i),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      color: StudioColors.muted,
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _banner(String message, Color background, Color border, Color icon, IconData glyph) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(glyph, size: 17, color: icon),
          const SizedBox(width: 9),
          Expanded(child: Text(message, style: TextStyle(fontSize: 12, color: icon, height: 1.4))),
        ],
      ),
    );
  }

  Widget _footer() {
    return const Center(
      child: Text(
        'Uses Nara Mini v1 by Nara contributors (naraaudio.app) · Apache 2.0\n'
        'Runs fully on device · 24 kHz mono · no audio leaves the phone',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 10.5, color: StudioColors.muted, height: 1.6),
      ),
    );
  }
}

class _StageBackground extends StatelessWidget {
  const _StageBackground();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Container(color: StudioColors.background),
        Positioned(top: -120, left: -80, child: _glow(const Color(0x558B5CF6), 320)),
        Positioned(top: 140, right: -110, child: _glow(const Color(0x3D22D3EE), 280)),
        Positioned(bottom: -160, left: 40, child: _glow(const Color(0x2AF472B6), 340)),
      ],
    );
  }

  Widget _glow(Color color, double size) {
    return Container(
      height: size,
      width: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    );
  }
}
