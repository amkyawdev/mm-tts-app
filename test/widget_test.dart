import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mm_tts/theme.dart';
import 'package:mm_tts/widgets/voice_chip.dart';
import 'package:mm_tts/widgets/waveform.dart';
import 'package:nara_engine/nara_engine.dart';

void main() {
  testWidgets('voice chip shows label and ready state', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildStudioTheme(),
        home: Scaffold(
          body: VoiceChip(
            voice: const NaraVoiceInfo(id: 'shoon', label: 'Shoon', ready: true),
            selected: true,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.text('Shoon'), findsOneWidget);
    expect(find.text('ready'), findsOneWidget);
  });

  testWidgets('waveform paints without data', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Waveform(peaks: []))),
    );
    expect(find.byType(Waveform), findsOneWidget);
  });

  test('speech model reports realtime factor', () {
    final speech = NaraSpeech.fromMap({
      'path': '/tmp/a.wav',
      'durationMs': 3000,
      'elapsedMs': 1000,
      'phonemes': 'ma→',
      'peaks': [0.1, 0.4],
    });
    expect(speech.realtimeFactor, 3.0);
    expect(speech.peaks.length, 2);
  });
}
