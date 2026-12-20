// PLACEHOLDER. Replace this file by running `flutterfire configure` in the
// project folder (see SETUP.md). That command writes the real values for your
// Firebase project here.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static const FirebaseOptions currentPlatform = FirebaseOptions(
    apiKey: 'REPLACE_ME',
    appId: 'REPLACE_ME',
    messagingSenderId: 'REPLACE_ME',
    projectId: 'REPLACE_ME',
  );

  static bool get isPlaceholder => currentPlatform.apiKey == 'REPLACE_ME';
}
