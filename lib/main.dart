import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'streaming/stream_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cricket is filmed sideways, so the streaming test runs in landscape only.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const CricketApp());
}

class CricketApp extends StatelessWidget {
  const CricketApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cricket App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1E6F3E),
        useMaterial3: true,
      ),
      home: const StreamPage(),
    );
  }
}
