import 'package:shared_preferences/shared_preferences.dart';

/// Where to send a match's live video. Saved only on this phone, because a
/// stream key lets anyone stream to the channel and must not be shared.
class StreamSettings {
  static const defaultServer = 'rtmp://a.rtmp.youtube.com/live2';

  StreamSettings({this.server = defaultServer, this.streamKey = ''});

  String server;
  String streamKey;

  bool get isComplete => server.isNotEmpty && streamKey.isNotEmpty;

  String get url {
    final base = server.endsWith('/')
        ? server.substring(0, server.length - 1)
        : server;
    return '$base/$streamKey';
  }

  static Future<StreamSettings> load(String matchId) async {
    final prefs = await SharedPreferences.getInstance();
    return StreamSettings(
      server: prefs.getString('stream_server_$matchId') ?? defaultServer,
      streamKey: prefs.getString('stream_key_$matchId') ?? '',
    );
  }

  Future<void> save(String matchId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('stream_server_$matchId', server.trim());
    await prefs.setString('stream_key_$matchId', streamKey.trim());
  }
}
