import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:haishin_kit/haishin_kit.dart';
import 'package:permission_handler/permission_handler.dart';

import '../scoring/test_score.dart';
import 'score_bar_renderer.dart';
import 'settings_page.dart';
import 'stream_settings.dart';

/// Step 1 streaming test: camera preview, a live score bar drawn onto the
/// video, test scoring buttons, and a Go live button that sends the video to
/// YouTube over RTMP.
class StreamPage extends StatefulWidget {
  const StreamPage({super.key});

  @override
  State<StreamPage> createState() => _StreamPageState();
}

class _StreamPageState extends State<StreamPage> {
  // The stream is always 720p landscape, the standard for YouTube.
  static const _videoSize = ScreenObjectSize(width: 1280, height: 720);
  static const _videoSettings = VideoCodecSettings(
    width: 1280,
    height: 720,
    bitrate: 2500 * 1000,
  );

  final _score = TestScore();
  StreamSettings _settings = StreamSettings();
  MediaMixer? _mixer;
  StreamSession? _session;
  ImageScreenObject? _scoreBar;
  bool _initializing = false;
  bool _busy = false;
  bool _permissionDenied = false;
  String? _error;
  Future<void> _pendingScoreBar = Future.value();

  @override
  void initState() {
    super.initState();
    _score.addListener(_updateScoreBar);
    _initialize();
  }

  @override
  void dispose() {
    _score.removeListener(_updateScoreBar);
    _score.dispose();
    unawaited(_release());
    super.dispose();
  }

  Future<void> _release() async {
    final session = _session;
    final mixer = _mixer;
    _session = null;
    _mixer = null;
    _scoreBar = null;
    try {
      await session?.dispose();
    } catch (error) {
      debugPrint('Could not release session: $error');
    }
    try {
      await _pendingScoreBar;
      await mixer?.dispose();
    } catch (error) {
      debugPrint('Could not release camera: $error');
    }
  }

  Future<void> _initialize() async {
    if (_initializing) return;
    setState(() {
      _initializing = true;
      _error = null;
      _permissionDenied = false;
    });
    MediaMixer? mixer;
    StreamSession? session;
    try {
      _settings = await StreamSettings.load();

      final permissions = await [
        Permission.camera,
        Permission.microphone,
      ].request();
      if (permissions.values.any((status) => !status.isGranted)) {
        _permissionDenied = true;
        throw StateError('Camera and microphone access are needed to stream.');
      }

      final sources = await HaishinKitPlatformInterface.instance.videoSources;
      if (sources.isEmpty) throw StateError('No camera found on this phone.');
      // Prefer the back camera, which is the one pointed at the pitch.
      final backCamera = sources.firstWhere(
        (source) => source.position == CameraPosition.back,
        orElse: () => sources.first,
      );

      mixer = await MediaMixer.create();
      await mixer.attachAudio(0, AudioSource());
      await mixer.attachVideo(0, backCamera);
      await mixer.screen?.resize(_videoSize);

      final scoreBar = ImageScreenObject()
        ..verticalAlignment = VerticalAlignment.bottom
        ..horizontalAlignment = HorizontalAlignment.center
        ..layoutMargin = const ScreenObjectEdgeInsets(
          top: 0,
          left: 0,
          bottom: 24,
          right: 0,
        )
        ..size = const ScreenObjectSize(
          width: ScoreBarRenderer.width,
          height: ScoreBarRenderer.height,
        );
      final png = await ScoreBarRenderer.render(_score);
      scoreBar.setImage(ImageScreenObjectFormat.png, png.buffer);
      mixer.screen?.addChild(scoreBar);

      await mixer.startRunning();

      session = await StreamSession.create(
        _settings.url,
        StreamSessionMode.publish,
      );
      await session.setVideoSettings(_videoSettings);

      if (!mounted) {
        await session.dispose();
        await mixer.dispose();
        return;
      }
      setState(() {
        _mixer = mixer;
        _session = session;
        _scoreBar = scoreBar;
      });
    } catch (error) {
      await session?.dispose();
      await mixer?.dispose();
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _initializing = false);
    }
  }

  /// Redraws the score bar image whenever the test score changes.
  void _updateScoreBar() {
    setState(() {});
    _pendingScoreBar = _pendingScoreBar.then((_) async {
      final scoreBar = _scoreBar;
      if (scoreBar == null) return;
      final png = await ScoreBarRenderer.render(_score);
      scoreBar.setImage(ImageScreenObjectFormat.png, png.buffer);
    }).catchError((Object error) {
      debugPrint('Could not update score bar: $error');
    });
  }

  Future<void> _toggleLive(StreamSessionReadyState state) async {
    final session = _session;
    if (session == null || _busy) return;
    if (!_settings.isComplete) {
      await _openSettings();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (state == StreamSessionReadyState.open ||
          state == StreamSessionReadyState.connecting) {
        await session.close();
      } else {
        await session.setVideoSize(width: 1280, height: 720);
        await session.connect();
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSettings() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SettingsPage(settings: _settings)),
    );
    if (saved == true && mounted) {
      // The stream URL is fixed when the session is created, so rebuild it.
      await _release();
      if (mounted) setState(() {});
      await _initialize();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      backgroundColor: Colors.black,
      body: session == null
          ? _StatusPanel(
              loading: _initializing,
              error: _error,
              permissionDenied: _permissionDenied,
              onRetry: _initialize,
            )
          : StreamBuilder<StreamSessionReadyState>(
              stream: session.readyState,
              initialData: StreamSessionReadyState.closed,
              builder: (context, snapshot) {
                final state = snapshot.data ?? StreamSessionReadyState.closed;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    StreamSessionView(
                      session,
                      videoGravity: VideoGravity.resizeAspect,
                    ),
                    Positioned(
                      top: 12,
                      left: 12,
                      right: 12,
                      child: SafeArea(
                        bottom: false,
                        child: Row(
                          children: [
                            _LiveBadge(state: state),
                            const Spacer(),
                            IconButton.filledTonal(
                              tooltip: 'Stream settings',
                              onPressed: state == StreamSessionReadyState.closed
                                  ? _openSettings
                                  : null,
                              icon: const Icon(Icons.settings),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_error != null)
                      Positioned(
                        top: 70,
                        left: 12,
                        right: 12,
                        child: SafeArea(
                          child: Material(
                            color: Colors.red.shade700,
                            borderRadius: BorderRadius.circular(8),
                            child: ListTile(
                              dense: true,
                              textColor: Colors.white,
                              iconColor: Colors.white,
                              title: Text(_error!),
                              trailing: IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(() => _error = null),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 12,
                      top: 0,
                      bottom: 0,
                      child: SafeArea(
                        child: Center(
                          child: _ScoringPad(score: _score),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: SafeArea(
                        top: false,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                state == StreamSessionReadyState.closed
                                ? Colors.red
                                : Colors.grey.shade800,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 16,
                            ),
                          ),
                          onPressed: _busy ? null : () => _toggleLive(state),
                          icon: Icon(
                            state == StreamSessionReadyState.closed
                                ? Icons.wifi_tethering
                                : Icons.stop,
                          ),
                          label: Text(
                            state == StreamSessionReadyState.closed
                                ? (_settings.isComplete
                                      ? 'Go live'
                                      : 'Add stream key')
                                : 'Stop',
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}

class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.state});

  final StreamSessionReadyState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      StreamSessionReadyState.open => ('LIVE', Colors.red),
      StreamSessionReadyState.connecting => ('Connecting…', Colors.orange),
      StreamSessionReadyState.closing => ('Stopping…', Colors.orange),
      StreamSessionReadyState.closed => ('Not live', Colors.grey.shade700),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

/// Test buttons that change the score so we can watch the overlay update.
class _ScoringPad extends StatelessWidget {
  const _ScoringPad({required this.score});

  final TestScore score;

  @override
  Widget build(BuildContext context) {
    Widget button(String label, VoidCallback onTap, {Color? color}) => Padding(
      padding: const EdgeInsets.all(3),
      child: SizedBox(
        width: 52,
        height: 44,
        child: FilledButton(
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            backgroundColor: color ?? Colors.black54,
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button('0', () => score.addRuns(0)),
            button('1', () => score.addRuns(1)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button('2', () => score.addRuns(2)),
            button('3', () => score.addRuns(3)),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button('4', () => score.addRuns(4), color: Colors.blue),
            button('6', () => score.addRuns(6), color: Colors.purple),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            button('W', score.addWicket, color: Colors.red),
            button('Wd', score.addWide),
          ],
        ),
        button('Reset', score.reset, color: Colors.grey.shade800),
      ],
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({
    required this.loading,
    required this.error,
    required this.permissionDenied,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final bool permissionDenied;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              const Text(
                'Starting camera…',
                style: TextStyle(color: Colors.white),
              ),
            ] else ...[
              Text(
                error ?? 'Camera is not available.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                children: [
                  FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  if (permissionDenied)
                    OutlinedButton(
                      onPressed: openAppSettings,
                      child: const Text('Open app settings'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
