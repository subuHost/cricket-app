import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Match and tournament alerts (start, wickets, innings break, result).
///
/// Following subscribes this phone to a topic; the Cloud Function in
/// `functions/` sends the alerts when the scorer's phone updates the match.
class Notifications {
  Notifications._();

  static final instance = Notifications._();

  static String matchTopic(String id) => 'match_$id';
  static String tournamentTopic(String id) => 'tournament_$id';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<bool> isFollowing(String topic) async =>
      (await _prefs).getStringList('topics')?.contains(topic) ?? false;

  /// Returns false when the person did not allow notifications.
  Future<bool> follow(String topic) async {
    final settings = await FirebaseMessaging.instance.requestPermission();
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      return false;
    }
    await FirebaseMessaging.instance.subscribeToTopic(topic);
    final prefs = await _prefs;
    final topics = {...?prefs.getStringList('topics'), topic};
    await prefs.setStringList('topics', topics.toList());
    return true;
  }

  Future<void> unfollow(String topic) async {
    try {
      await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
    } catch (e) {
      debugPrint('Unsubscribe failed: $e');
    }
    final prefs = await _prefs;
    final topics = {...?prefs.getStringList('topics')}..remove(topic);
    await prefs.setStringList('topics', topics.toList());
  }
}
