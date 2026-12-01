import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nara_engine/nara_engine.dart';

import 'screens/onboarding_screen.dart';
import 'screens/studio_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: StudioColors.background,
    ),
  );
  runApp(const MyanmarTtsApp());
}

class MyanmarTtsApp extends StatelessWidget {
  const MyanmarTtsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Myanmar TTS App',
      debugShowCheckedModeBanner: false,
      theme: buildStudioTheme(),
      home: const _Gate(),
    );
  }
}

/// Shows the onboarding once, then the studio.
class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  bool? _seenOnboarding;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    String? value;
    try {
      value = await NaraTts.prefGet('onboarding_v1');
    } catch (_) {
      value = null;
    }
    if (!mounted) return;
    setState(() => _seenOnboarding = value == 'done');
  }

  Future<void> _finishOnboarding() async {
    try {
      await NaraTts.prefSet('onboarding_v1', 'done');
    } catch (_) {}
    if (!mounted) return;
    setState(() => _seenOnboarding = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_seenOnboarding == null) {
      return const Scaffold(
        backgroundColor: StudioColors.background,
        body: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (!_seenOnboarding!) {
      return OnboardingScreen(onDone: _finishOnboarding);
    }
    return const StudioScreen();
  }
}
