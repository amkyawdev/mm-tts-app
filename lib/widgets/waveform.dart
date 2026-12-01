import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// Bar-style waveform with a played/unplayed split.
class Waveform extends StatelessWidget {
  const Waveform({
    super.key,
    required this.peaks,
    this.progress = 0,
    this.height = 74,
    this.bars = 48,
  });

  final List<double> peaks;
  final double progress;
  final double height;
  final int bars;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _WavePainter(peaks, progress, bars)),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.peaks, this.progress, this.bars);

  final List<double> peaks;
  final double progress;
  final int bars;

  @override
  void paint(Canvas canvas, Size size) {
    if (peaks.isEmpty) return;
    final slot = size.width / bars;
    final barWidth = math.max(2.0, slot * 0.42);
    final played = progress * size.width;
    final paint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < bars; i++) {
      final start = (i * peaks.length / bars).floor();
      final end = math.max(start + 1, ((i + 1) * peaks.length / bars).ceil());
      var peak = 0.0;
      for (var j = start; j < math.min(end, peaks.length); j++) {
        peak = math.max(peak, peaks[j]);
      }
      final normalized = (peak * 1.9).clamp(0.05, 1.0);
      final barHeight = normalized * size.height;
      final x = i * slot + (slot - barWidth) / 2;
      final y = (size.height - barHeight) / 2;
      final isPlayed = x + barWidth / 2 <= played;
      paint.color = isPlayed
          ? StudioColors.cyan
          : StudioColors.violet.withValues(alpha: 0.42);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barWidth, barHeight),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) =>
      old.progress != progress || old.peaks != peaks;
}

/// Animated "thinking" bar shown while the model runs.
class GeneratingBars extends StatefulWidget {
  const GeneratingBars({super.key, this.height = 74});

  final double height;

  @override
  State<GeneratingBars> createState() => _GeneratingBarsState();
}

class _GeneratingBarsState extends State<GeneratingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: widget.height,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _PulsePainter(_controller.value),
        ),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  _PulsePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 40;
    final slot = size.width / bars;
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < bars; i++) {
      final phase = (t * 2 * math.pi) + i * 0.42;
      final amp = 0.18 + 0.62 * ((math.sin(phase) + 1) / 2);
      final barHeight = amp * size.height;
      final barWidth = slot * 0.42;
      final x = i * slot + (slot - barWidth) / 2;
      paint.color = Color.lerp(
        StudioColors.violet.withValues(alpha: 0.35),
        StudioColors.cyan,
        (math.sin(phase) + 1) / 2,
      )!;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - barHeight) / 2, barWidth, barHeight),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PulsePainter old) => old.t != t;
}
