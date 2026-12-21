import 'package:shared_preferences/shared_preferences.dart';

/// Scoring choices saved on this phone only.
class ScoringPrefs {
  static const _wagonWheelKey = 'scoring_ask_shot_zone';

  /// Whether to ask where each scoring shot went (for the wagon wheel).
  /// On by default; scorers who want speed can turn it off.
  static Future<bool> askShotZone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_wagonWheelKey) ?? true;
  }

  static Future<void> setAskShotZone(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wagonWheelKey, value);
  }
}
