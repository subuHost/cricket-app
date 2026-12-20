import 'package:shared_preferences/shared_preferences.dart';

/// Where to send the live video. Saved on the phone between app launches.
///
/// For YouTube, the server URL is fixed and the stream key comes from
/// YouTube Studio > Create > Go live > Stream. In step 5 the app will create
/// the YouTube event and fetch the key automatically after Google sign-in.
class StreamSettings {
  static const defaultServer = 'rtmp://a.rtmp.youtube.com/live2';
  static const _serverKey = 'stream_server';
  static const _streamKeyKey = 'stream_key';

  String server;
  String streamKey;

  StreamSettings({this.server = defaultServer, this.streamKey = ''});

  bool get isComplete => server.isNotEmpty && streamKey.isNotEmpty;

  String get url {
    final base = server.endsWith('/') ? server.substring(0, server.length - 1) : server;
    return '$base/$streamKey';
  }

  static Future<StreamSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    return StreamSettings(
      server: prefs.getString(_serverKey) ?? defaultServer,
      streamKey: prefs.getString(_streamKeyKey) ?? '',
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverKey, server.trim());
    await prefs.setString(_streamKeyKey, streamKey.trim());
  }
}
