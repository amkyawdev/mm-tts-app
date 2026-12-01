import 'package:flutter/material.dart';

/// Nara Studio design tokens: dark stage, violet-to-cyan accents.
class StudioColors {
  static const background = Color(0xFF07070C);
  static const surface = Color(0xFF111119);
  static const surfaceHigh = Color(0xFF191926);
  static const stroke = Color(0xFF262636);
  static const violet = Color(0xFF8B5CF6);
  static const cyan = Color(0xFF22D3EE);
  static const pink = Color(0xFFF472B6);
  static const text = Color(0xFFF2F0FA);
  static const muted = Color(0xFF8C89A6);

  static const primaryGradient = LinearGradient(
    colors: [violet, cyan],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

ThemeData buildStudioTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: StudioColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: StudioColors.violet,
      secondary: StudioColors.cyan,
      surface: StudioColors.surface,
    ),
    textTheme: base.textTheme.apply(
      bodyColor: StudioColors.text,
      displayColor: StudioColors.text,
      fontFamily: 'Roboto',
    ),
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: StudioColors.violet,
      inactiveTrackColor: StudioColors.stroke,
      thumbColor: StudioColors.cyan,
      trackHeight: 3,
    ),
    splashFactory: InkSparkle.splashFactory,
  );
}

/// Card surface used across the studio.
class StudioCard extends StatelessWidget {
  const StudioCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.gradient});

  final Widget child;
  final EdgeInsets padding;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: StudioColors.surface,
        gradient: gradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: StudioColors.stroke),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10)),
        ],
      ),
      child: child,
    );
  }
}

/// Small uppercase label.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          text.toUpperCase(),
          style: const TextStyle(
            color: StudioColors.muted,
            fontSize: 11,
            letterSpacing: 1.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        ?trailing,
      ],
    );
  }
}
