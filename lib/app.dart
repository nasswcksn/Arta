import 'package:material_ui/material_ui.dart';

import 'core/theme/theme.dart';
import 'features/splash/splash_screen.dart';

/// Root widget for Arta.
class ArtaApp extends StatelessWidget {
  const ArtaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Arta',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const SplashGate(),
    );
  }
}
