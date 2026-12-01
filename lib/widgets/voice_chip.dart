import 'package:flutter/material.dart';
import 'package:nara_engine/nara_engine.dart';

import '../theme.dart';

const _voiceGradients = <String, List<Color>>{
  'shoon': [Color(0xFF8B5CF6), Color(0xFF6366F1)],
  'thazin': [Color(0xFFF472B6), Color(0xFFFB7185)],
  'ko-banyar': [Color(0xFF22D3EE), Color(0xFF34D399)],
  'htet-myat': [Color(0xFFFBBF24), Color(0xFFF97316)],
};

/// Horizontal voice picker card.
class VoiceChip extends StatelessWidget {
  const VoiceChip({
    super.key,
    required this.voice,
    required this.selected,
    required this.onTap,
  });

  final NaraVoiceInfo voice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gradient = _voiceGradients[voice.id] ?? _voiceGradients.values.first;
    final initial = voice.label.substring(0, 1);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 108,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? StudioColors.surfaceHigh : StudioColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? StudioColors.violet : StudioColors.stroke,
            width: selected ? 1.6 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: StudioColors.violet.withValues(alpha: 0.28), blurRadius: 18)]
              : null,
        ),
        child: Column(
          children: [
            Container(
              height: 42,
              width: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: gradient),
              ),
              child: Text(
                initial,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0A0A12),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              voice.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? StudioColors.text : StudioColors.muted,
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  voice.ready ? Icons.check_circle_rounded : Icons.cloud_download_rounded,
                  size: 11,
                  color: voice.ready ? const Color(0xFF34D399) : StudioColors.muted,
                ),
                const SizedBox(width: 3),
                Text(
                  voice.ready ? 'ready' : '165 MB',
                  style: TextStyle(
                    fontSize: 10,
                    color: voice.ready ? const Color(0xFF34D399) : StudioColors.muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
