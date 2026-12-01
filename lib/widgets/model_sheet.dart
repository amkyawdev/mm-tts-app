import 'package:flutter/material.dart';

import '../state/studio_state.dart';
import '../theme.dart';
import 'package:nara_engine/nara_engine.dart';

/// Bottom sheet with voice-pack management and engine information.
Future<void> showModelSheet(BuildContext context, StudioState state) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => AnimatedBuilder(
      animation: state,
      builder: (context, _) => Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 26),
        decoration: const BoxDecoration(
          color: StudioColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(top: BorderSide(color: StudioColors.stroke)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: StudioColors.stroke,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            _ServerCard(state: state),
            const SizedBox(height: 18),
            const Text(
              'Voice packs',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Each pack is a 24 kHz ONNX voice (~165 MB) downloaded once and stored on device.',
              style: TextStyle(fontSize: 12.5, color: StudioColors.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            for (final voice in state.voices)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _VoiceRow(
                  voice: voice,
                  busy: state.downloadingVoice == voice.id,
                  fraction: state.downloadingVoice == voice.id ? state.downloadFraction : null,
                  onDownload: () => state.downloadVoice(voice.id),
                ),
              ),
            const SizedBox(height: 6),
            const Divider(color: StudioColors.stroke),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.memory_rounded, size: 15, color: StudioColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Nara Mini v1 · Kokoro-based · ONNX Runtime ${state.threads} threads',
                    style: const TextStyle(fontSize: 12, color: StudioColors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Text(
              'Uses Nara Mini v1 by Nara contributors (naraaudio.app), licensed under Apache 2.0. '
              'English pronunciation from CMUdict (BSD-2).',
              style: TextStyle(fontSize: 11, color: StudioColors.muted, height: 1.45),
            ),
            const SizedBox(height: 14),
            const _Diagnostics(),
          ],
        ),
      ),
    ),
  );
}

class _VoiceRow extends StatelessWidget {
  const _VoiceRow({
    required this.voice,
    required this.busy,
    required this.fraction,
    required this.onDownload,
  });

  final NaraVoiceInfo voice;
  final bool busy;
  final double? fraction;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: StudioColors.surfaceHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: StudioColors.stroke),
      ),
      child: Row(
        children: [
          Container(
            height: 34,
            width: 34,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: StudioColors.primaryGradient,
            ),
            child: Text(
              voice.label.substring(0, 1),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: Color(0xFF0A0A12),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  voice.label,
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  busy
                      ? 'Downloading ${((fraction ?? 0) * 100).toStringAsFixed(0)}%'
                      : (voice.ready ? 'Installed' : 'Not installed'),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: voice.ready ? const Color(0xFF34D399) : StudioColors.muted,
                  ),
                ),
                if (busy) ...[
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: fraction,
                      minHeight: 4,
                      backgroundColor: StudioColors.stroke,
                      valueColor: const AlwaysStoppedAnimation(StudioColors.cyan),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (voice.ready)
            const Icon(Icons.check_circle_rounded, color: Color(0xFF34D399), size: 20)
          else
            IconButton(
              onPressed: busy ? null : onDownload,
              icon: const Icon(Icons.download_rounded),
              color: StudioColors.cyan,
            ),
        ],
      ),
    );
  }
}


/// Live engine state, so a failure can be read off the device.
class _Diagnostics extends StatelessWidget {
  const _Diagnostics();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: StudioColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: StudioColors.stroke),
      ),
      child: FutureBuilder<Map<String, String>>(
        future: NaraTts.diagnostics(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Text('reading engine state…',
                style: TextStyle(fontSize: 11, color: StudioColors.muted));
          }
          final data = snapshot.data!;
          final failed = (data['lastError'] ?? 'none') != 'none';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ENGINE DIAGNOSTICS',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                      color: StudioColors.muted)),
              const SizedBox(height: 8),
              for (final key in const [
                'engineVoice',
                'sampleRate',
                'maxTokens',
                'deviceRamMb',
                'freeRamMb',
                'lowRam',
                'assets',
                'voicesDir',
                'lastRunExit',
                'lastRunExitWhen',
                'lastExit',
                'lastExitWhen',
                'lastExitDetail',
                'javaCrashWhen',
                'javaCrash',
              ])
                _row(key, data[key] ?? '-'),
              _row('lastError', data['lastError'] ?? '-', highlight: failed),
            ],
          );
        },
      ),
    );
  }

  Widget _row(String key, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(key,
                style: const TextStyle(fontSize: 10.5, color: StudioColors.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 10.5,
                height: 1.35,
                fontFamily: 'monospace',
                color: highlight ? const Color(0xFFFB7185) : StudioColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// Lets the studio talk to a remote Myanmar TTS server instead of the phone.
class _ServerCard extends StatefulWidget {
  const _ServerCard({required this.state});

  final StudioState state;

  @override
  State<_ServerCard> createState() => _ServerCardState();
}

class _ServerCardState extends State<_ServerCard> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.state.serverUrl ?? '');
  String? _status;
  bool _testing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.state.setServer(_controller.text);
    setState(() => _status = 'saved');
  }

  Future<void> _test() async {
    await widget.state.setServer(_controller.text);
    setState(() {
      _testing = true;
      _status = 'testing…';
    });
    try {
      final body = await widget.state.testServer();
      setState(() => _status = body.length > 120 ? '${body.substring(0, 120)}…' : body);
    } catch (e) {
      setState(() => _status = 'failed: $e');
    } finally {
      setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: StudioColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: widget.state.useServer ? StudioColors.cyan : StudioColors.stroke,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('SERVER MODE',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                      color: StudioColors.muted)),
              const Spacer(),
              Switch(
                value: widget.state.useServer,
                onChanged: widget.state.setUseServer,
                activeThumbColor: StudioColors.cyan,
              ),
            ],
          ),
          TextField(
            controller: _controller,
            style: const TextStyle(fontSize: 12),
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'https://xxxx.trycloudflare.com',
              hintStyle: TextStyle(fontSize: 12, color: StudioColors.muted),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton(onPressed: _save, child: const Text('Save')),
              TextButton(
                onPressed: _testing ? null : _test,
                child: const Text('Test'),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _status ?? 'off = on-device · on = server (falls back on-device)',
                  style: const TextStyle(fontSize: 10.5, color: StudioColors.muted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
