import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/firebase_options.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/app/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (error) {
    runApp(_SetupNeeded(error: error.toString()));
    return;
  }
  // Send crashes from testers' phones to Firebase Crashlytics (not while
  // developing, so the console only shows real users' problems).
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(
    !kDebugMode,
  );
  FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };
  await AuthService.instance.start();
  // Ads are optional; the app works even if they fail to start.
  MobileAds.instance.initialize().ignore();
  runApp(const ProviderScope(child: CricketApp()));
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
