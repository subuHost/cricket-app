import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:cricket_app/features/auth/data/auth_service.dart';

class YouTubeLive {
  const YouTubeLive({
    required this.serverUrl,
    required this.streamKey,
    required this.watchUrl,
  });

  final String serverUrl;
  final String streamKey;
  final String watchUrl;
}

/// Creates a YouTube live event on the organiser's own channel, using the
/// YouTube Data API v3, and returns where to send the video.
///
/// The organiser signs in with Google and allows "Manage your YouTube
/// account". The channel must already be enabled for live streaming.
class YouTubeService {
  static const _scope = 'https://www.googleapis.com/auth/youtube';
  static const _api = 'https://www.googleapis.com/youtube/v3';

  static Future<YouTubeLive> createLive({
    required String title,
    String description = '',
    String privacy = 'public',
  }) async {
    final token = await AuthService.instance.accessTokenFor([_scope]);
    final headers = {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };

    // 1. The broadcast (what viewers see on YouTube).
    final broadcast = await _post(
      '$_api/liveBroadcasts?part=snippet,status,contentDetails',
      headers,
      {
        'snippet': {
          'title': title.length > 100 ? title.substring(0, 100) : title,
          'description': description,
          'scheduledStartTime': DateTime.now().toUtc().toIso8601String(),
        },
        'status': {'privacyStatus': privacy, 'selfDeclaredMadeForKids': false},
        'contentDetails': {
          'enableAutoStart': true,
          'enableAutoStop': true,
          'latencyPreference': 'low',
        },
      },
    );
    final broadcastId = broadcast['id'] as String;

    // 2. The stream (where the phone sends video).
    final stream = await _post('$_api/liveStreams?part=snippet,cdn', headers, {
      'snippet': {
        'title': title.length > 100 ? title.substring(0, 100) : title,
      },
      'cdn': {
        'ingestionType': 'rtmp',
        'resolution': '720p',
        'frameRate': '30fps',
      },
    });
    final streamId = stream['id'] as String;
    final ingestion = Map<String, dynamic>.from(
      (stream['cdn'] as Map)['ingestionInfo'] as Map,
    );

    // 3. Connect them, so video sent to the stream goes to the broadcast.
    final bind = await http.post(
      Uri.parse(
        '$_api/liveBroadcasts/bind?id=$broadcastId&part=id,contentDetails&streamId=$streamId',
      ),
      headers: headers,
    );
    _check(bind);

    return YouTubeLive(
      serverUrl: ingestion['ingestionAddress'] as String,
      streamKey: ingestion['streamName'] as String,
      watchUrl: 'https://www.youtube.com/watch?v=$broadcastId',
    );
  }

  static Future<Map<String, dynamic>> _post(
    String url,
    Map<String, String> headers,
    Map<String, dynamic> body,
  ) async {
    final response = await http.post(
      Uri.parse(url),
      headers: headers,
      body: jsonEncode(body),
    );
    _check(response);
    return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
  }

  static void _check(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    var message = 'YouTube error ${r.statusCode}';
    try {
      final error = (jsonDecode(r.body) as Map)['error'] as Map;
      message = '${error['message']}';
      if (message.contains('liveStreamingNotEnabled') ||
          r.body.contains('liveStreamingNotEnabled')) {
        message =
            'Live streaming is not turned on for this YouTube channel yet. '
            'Verify the channel at youtube.com/features and wait up to 24 hours.';
      }
    } catch (_) {}
    throw Exception(message);
  }
}
