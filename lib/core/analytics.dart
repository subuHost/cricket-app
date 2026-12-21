import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// A few usage events, so we can see which features local teams use.
/// No personal details are sent.
class Analytics {
  static Future<void> log(String event, [Map<String, Object>? params]) async {
    try {
      await FirebaseAnalytics.instance.logEvent(
        name: event,
        parameters: params,
      );
    } catch (e) {
      debugPrint('Analytics failed: $e');
    }
  }
}
