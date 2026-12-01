import 'package:flutter/material.dart';

import '../state/studio_state.dart';
import '../theme.dart';
import '../widgets/model_sheet.dart';
import '../widgets/voice_chip.dart';
import '../widgets/waveform.dart';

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
                    const SizedBox(height: 22),
                    const SectionLabel('Voice'),
                    const SizedBox(height: 10),
                    _voiceStrip(),
                    const SizedBox(height: 20),
                    _composer(),
                    const SizedBox(height: 16),
                    _generateButton(),
                    if (_state.error != null) ...[
                      const SizedBox(height: 12),
                      _errorBanner(_state.error!),
                    ],
                    const SizedBox(height: 20),
                    _outputCard(),
                    if (_state.history.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      const SectionLabel('Recent'),
                      const SizedBox(height: 10),
                      _historyStrip(),
                    ],
                    const SizedBox(height: 26),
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
          height: 44,
          width: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: StudioColors.primaryGradient,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(color: StudioColors.violet.withValues(alpha: 0.45), blurRadius: 18),
            ],
          ),
          child: const Text(
            'N',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900, color: Color(0xFF07070C)),
          ),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'NARA STUDIO',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1.2),
            ),
            Text(
              'မြန်မာ အသံထုတ်စက် · on-device',
              style: TextStyle(fontSize: 11.5, color: StudioColors.muted),
            ),
          ],
        ),
        const Spacer(),
        _pill(
          icon: _state.ready ? Icons.bolt_rounded : Icons.cloud_off_rounded,
          label: _state.booting ? 'booting' : (_state.ready ? 'engine ready' : 'no voice'),
          color: _state.ready ? const Color(0xFF34D399) : StudioColors.muted,
        ),
        const SizedBox(width: 8),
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

  Widget _pill({required IconData icon, required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: StudioColors.surface,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: StudioColors.stroke),
      ),
      child: Row(
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _voiceStrip() {
    if (_state.voices.isEmpty) {
      return const SizedBox(
        height: 118,
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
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
            trailing: Text(
              '${_controller.text.characters.length} chars',
              style: const TextStyle(fontSize: 11, color: StudioColors.muted),
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _controller,
            onChanged: (value) => _state.setText(value),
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
                child: Text(
                  '${_state.speed.toStringAsFixed(1)}×',
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _generateButton() {
    final busy = _state.generating;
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
                        Text(
                          'Generate speech',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF07070C),
                          ),
                        ),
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
            const Text(
              'အသံထုတ်ရန် Generate ကို နှိပ်ပါ',
              style: TextStyle(fontSize: 13, color: StudioColors.muted),
            ),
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
            trailing: speech == null
                ? null
                : _pill(
                    icon: Icons.speed_rounded,
                    label: '${speech.realtimeFactor.toStringAsFixed(1)}× realtime',
                    color: StudioColors.cyan,
                  ),
          ),
          const SizedBox(height: 12),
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
                        '${_state.voices.isEmpty ? '' : _state.activeVoice?.label ?? ''}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'rendered in ${speech.elapsedMs} ms',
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
                        child: Text(
                          speech.phonemes,
                          style: const TextStyle(fontSize: 13, height: 1.7, color: StudioColors.cyan),
                        ),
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

  Widget _historyStrip() {
    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _state.history.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final clip = _state.history[index];
          final active = index == _state.historyIndex;
          return GestureDetector(
            onTap: () => _state.playHistory(index),
            child: Container(
              width: 168,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: active ? StudioColors.surfaceHigh : StudioColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: active ? StudioColors.violet : StudioColors.stroke),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    clip.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${clip.voice} · ${(clip.speech.durationMs / 1000).toStringAsFixed(1)}s',
                    style: const TextStyle(fontSize: 10.5, color: StudioColors.muted),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _errorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF2A1218),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF7F1D3A)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, size: 17, color: Color(0xFFFB7185)),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: Color(0xFFFBCFE8), height: 1.4),
            ),
          ),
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
        Positioned(
          top: -120,
          left: -80,
          child: _glow(const Color(0x558B5CF6), 320),
        ),
        Positioned(
          top: 140,
          right: -110,
          child: _glow(const Color(0x3D22D3EE), 280),
        ),
        Positioned(
          bottom: -160,
          left: 40,
          child: _glow(const Color(0x2AF472B6), 340),
        ),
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
