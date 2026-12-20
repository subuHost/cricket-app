import 'package:firebase_core/firebase_core.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (error) {
    runApp(_SetupNeeded(error: error.toString()));
    return;
  }
  await AuthService.instance.start();
  // Ads are optional; the app works even if they fail to start.
  MobileAds.instance.initialize().ignore();
  runApp(const CricketApp());
}

/// Shown when Firebase has not been configured yet (see SETUP.md).
class _SetupNeeded extends StatelessWidget {
  const _SetupNeeded({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Firebase is not set up yet.\n\n'
              'Run "flutterfire configure" in the project folder, as described '
              'in SETUP.md, then restart the app.\n\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
