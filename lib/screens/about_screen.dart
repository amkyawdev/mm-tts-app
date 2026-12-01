import 'package:flutter/material.dart';

import '../theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const version = '1.3.0';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StudioColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('About', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Center(
            child: Container(
              height: 84,
              width: 84,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                gradient: StudioColors.primaryGradient,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(color: StudioColors.violet.withValues(alpha: 0.45), blurRadius: 28),
                ],
              ),
              child: const Icon(Icons.graphic_eq_rounded, size: 42, color: Color(0xFF07070C)),
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text('Myanmar TTS App',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          const Center(
            child: Text('Nara Studio · v$version',
                style: TextStyle(fontSize: 12.5, color: StudioColors.muted)),
          ),
          const SizedBox(height: 22),
          _section('အကြောင်း', [
            'မြန်မာစာသားကို ဖုန်းပေါ်မှာတင် အသံအဖြစ် ပြောင်းပေးတဲ့ app ပါ။ '
                'အသံဖန်တီးတဲ့အခါ အင်တာနက် မလိုပါ။ စာသားနဲ့ အသံ ဘယ်တော့မှ ဖုန်းကနေ မထွက်ပါ။',
          ]),
          _section('မော်ဒယ်', [
            'Nara Mini v1 (Kokoro-based) — မြန်မာ + အင်္ဂလိပ် အသံမော်ဒယ်။',
            'အသံ ၄ မျိုး: Shoon, Thazin, Ko Banyar, Htet Myat · 24 kHz mono',
            'ONNX Runtime 1.31 · CPU · on-device',
          ]),
          _section('နည်းပညာ', [
            'Flutter UI + Kotlin engine (MethodChannel)',
            'မြန်မာ G2P: syllable parser, lexicon, mined voicing/schwa rules',
            'အင်္ဂလိပ်: CMUdict အသံထွက်အဘိဓာန်',
            'MP3: jump3r (LAME ၏ Java port)',
          ]),
          _section('လိုင်စင်', [
            'App ကုဒ်: Apache-2.0',
            'Nara Mini v1: Apache-2.0 — Nara contributors (naraaudio.app)',
            'Kokoro: Apache-2.0 (hexgrad) · VoxCPM2: Apache-2.0 (OpenBMB)',
            'CMUdict: BSD-2 (Carnegie Mellon University)',
            'jump3r: LGPL-2.1',
          ]),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              'Uses Nara Mini v1 by Nara contributors\nhttps://naraaudio.app',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: StudioColors.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, List<String> lines) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: StudioCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title.toUpperCase(),
                style: const TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: StudioColors.muted)),
            const SizedBox(height: 8),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(line, style: const TextStyle(fontSize: 13, height: 1.55)),
              ),
          ],
        ),
      ),
    );
  }
}
