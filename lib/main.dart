import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  runApp(const NaraStudioApp());
}

class NaraStudioApp extends StatelessWidget {
  const NaraStudioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nara Studio',
      debugShowCheckedModeBanner: false,
      theme: buildStudioTheme(),
      home: const StudioScreen(),
    );
  }
}
