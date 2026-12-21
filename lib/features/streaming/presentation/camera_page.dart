import 'package:cricket_app/core/providers.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:haishin_kit/haishin_kit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/analytics.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/streaming/data/youtube_service.dart';
import 'package:cricket_app/features/streaming/presentation/score_bar_renderer.dart';
import 'package:cricket_app/features/streaming/data/stream_settings.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// Camera phone: films the match and streams it to YouTube with the live
/// score bar drawn on the video. The score comes from the match document,
/// so a different phone can do the scoring.
class CameraPage extends StatefulWidget {
  const CameraPage({super.key, required this.matchId});

  final String matchId;

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage> {
  static const _videoSize = ScreenObjectSize(width: 1280, height: 720);
  static const _videoSettings = VideoCodecSettings(
    width: 1280,
    height: 720,
    bitrate: 2500 * 1000,
  );
  StreamSubscription<CricketMatch?>? _matchSub;
  CricketMatch? _match;
  StreamSettings? _settings;

  MediaMixer? _mixer;
  StreamSession? _session;
  ImageScreenObject? _scoreBar;
  bool _initializing = false;
  bool _busy = false;
  bool _permissionDenied = false;
  String? _error;
  Future<void> _pendingScoreBar = Future.value();
  String _lastLiveKey = '';

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _matchSub = context
        .read(matchRepositoryProvider)
        .match(widget.matchId)
        .listen(
          (m) {
            _match = m;
            if (m != null) _updateScoreBar(m);
            if (mounted) setState(() {});
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e.toString());
          },
        );
    StreamSettings.load(widget.matchId).then((s) {
      if (!mounted) return;
      setState(() => _settings = s);
      if (s.isComplete) _initialize();
    });
  }

  @override
  void dispose() {
    _matchSub?.cancel();
    unawaited(_release());
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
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
    } catch (e) {
      debugPrint('Could not release session: $e');
    }
    try {
      await _pendingScoreBar;
      await mixer?.dispose();
    } catch (e) {
      debugPrint('Could not release camera: $e');
    }
  }

  Future<void> _initialize() async {
    final settings = _settings;
    if (_initializing || settings == null || !settings.isComplete) return;
    final logos = context.read(logoRepositoryProvider);
    setState(() {
      _initializing = true;
      _error = null;
      _permissionDenied = false;
    });
    MediaMixer? mixer;
    StreamSession? session;
    try {
      final permissions = await [
        Permission.camera,
        Permission.microphone,
      ].request();
      if (permissions.values.any((s) => !s.isGranted)) {
        _permissionDenied = true;
        throw StateError('Camera and microphone access are needed to stream.');
      }
      final sources = await HaishinKitPlatformInterface.instance.videoSources;
      if (sources.isEmpty) throw StateError('No camera found on this phone.');
      final back = sources.firstWhere(
        (s) => s.position == CameraPosition.back,
        orElse: () => sources.first,
      );

      mixer = await MediaMixer.create();
      await mixer.attachAudio(0, AudioSource());
      await mixer.attachVideo(0, back);
      await mixer.screen?.resize(_videoSize);

      final scoreBar = ImageScreenObject()
        ..verticalAlignment = VerticalAlignment.bottom
        ..horizontalAlignment = HorizontalAlignment.center
        ..layoutMargin = const ScreenObjectEdgeInsets(
          top: 0,
          left: 0,
          bottom: 20,
          right: 0,
        )
        ..size = const ScreenObjectSize(
          width: ScoreBarRenderer.width,
          height: ScoreBarRenderer.height,
        );
      final m = _match;
      final png = await ScoreBarRenderer.render(
        m?.live ?? const {},
        sponsor: m?.sponsorName ?? '',
        sponsorLogo: await logos.load(m?.sponsorLogoId ?? ''),
      );
      scoreBar.setImage(ImageScreenObjectFormat.png, png.buffer);
      mixer.screen?.addChild(scoreBar);
      await mixer.startRunning();

      session = await StreamSession.create(
        settings.url,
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
    } catch (e) {
      await session?.dispose();
      await mixer?.dispose();
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _initializing = false);
    }
  }

  void _updateScoreBar(CricketMatch m) {
    final key = '${m.live}${m.sponsorName}${m.sponsorLogoId}';
    final logos = context.read(logoRepositoryProvider);
    if (key == _lastLiveKey) return;
    _lastLiveKey = key;
    _pendingScoreBar = _pendingScoreBar
        .then((_) async {
          final bar = _scoreBar;
          if (bar == null) return;
          final png = await ScoreBarRenderer.render(
            m.live,
            sponsor: m.sponsorName,
            sponsorLogo: await logos.load(m.sponsorLogoId),
          );
          bar.setImage(ImageScreenObjectFormat.png, png.buffer);
        })
        .catchError((Object e) => debugPrint('Score bar update failed: $e'));
  }

  Future<void> _toggleLive(StreamSessionReadyState state) async {
    final session = _session;
    if (session == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final matches = context.read(matchRepositoryProvider);
    try {
      if (state == StreamSessionReadyState.closed) {
        await session.setVideoSize(width: 1280, height: 720);
        await session.connect();
        Analytics.log('stream_started');
        // The video's start time, so each ball can open at its moment in
        // the video. Kept when the stream is stopped and started again.
        if (_match?.streamStartAt == null) {
          unawaited(
            matches
                .markStreamStarted(widget.matchId)
                .catchError(
                  (Object e) => debugPrint('Could not save video start: $e'),
                ),
          );
        }
      } else {
        await session.close();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createYouTube() async {
    final m = _match;
    if (m == null) return;
    setState(() => _busy = true);
    final matches = context.read(matchRepositoryProvider);
    await runSafely(context, () async {
      final yt = await YouTubeService.createLive(
        title: '${m.title} | Live cricket',
        description: m.ground.isEmpty ? '' : 'At ${m.ground}',
      );
      final settings = StreamSettings(
        server: yt.serverUrl,
        streamKey: yt.streamKey,
      );
      await settings.save(m.id);
      // A new video: its start time is saved when this phone goes live.
      await matches.updateMatchFields(m.id, {
        'youtubeUrl': yt.watchUrl,
        'streamStartAt': null,
      });
      _settings = settings;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    await _release();
    await _initialize();
  }

  Future<void> _pasteKey() async {
    final current = _settings ?? StreamSettings();
    final key = TextEditingController(text: current.streamKey);
    final server = TextEditingController(text: current.server);
    final link = TextEditingController(text: _match?.youtubeUrl ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Stream settings')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'In YouTube Studio: Create > Go live > Stream. Copy the stream key.',
              ),
              TextField(
                controller: key,
                decoration: InputDecoration(labelText: tr('Stream key')),
              ),
              TextField(
                controller: server,
                decoration: const InputDecoration(labelText: 'Server URL'),
              ),
              TextField(
                controller: link,
                decoration: const InputDecoration(
                  labelText:
                      'YouTube watch link (optional, shared with viewers)',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Save')),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final settings = StreamSettings(
        server: server.text.trim(),
        streamKey: key.text.trim(),
      );
      await settings.save(widget.matchId);
      final newLink = link.text.trim();
      if (mounted &&
          newLink.isNotEmpty &&
          newLink != (_match?.youtubeUrl ?? '')) {
        await runSafely(
          context,
          // A different video: its start time is saved when this phone goes
          // live (or the organiser sets it under "Video sync").
          () => context.read(matchRepositoryProvider).updateMatchFields(
            widget.matchId,
            {'youtubeUrl': newLink, 'streamStartAt': null},
          ),
        );
      }
      _settings = settings;
      await _release();
      if (mounted) setState(() {});
      await _initialize();
    }
    key.dispose();
    server.dispose();
    link.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final session = _session;
    return Scaffold(
      backgroundColor: Colors.black,
      body: settings == null
          ? const Center(child: CircularProgressIndicator())
          : !settings.isComplete
          ? _setupPanel()
          : session == null
          ? _statusPanel()
          : StreamBuilder<StreamSessionReadyState>(
              stream: session.readyState,
              initialData: StreamSessionReadyState.closed,
              builder: (context, snap) => _preview(
                session,
                snap.data ?? StreamSessionReadyState.closed,
              ),
            ),
    );
  }

  Widget _setupPanel() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Where should the video go?',
            style: TextStyle(color: Colors.white, fontSize: 20),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _createYouTube,
            icon: const Icon(Icons.smart_display),
            label: Text(tr('Create YouTube live automatically')),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
            onPressed: _busy ? null : _pasteKey,
            icon: const Icon(Icons.key),
            label: Text(tr('Stream key')),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancel')),
          ),
        ],
      ),
    ),
  );

  Widget _statusPanel() => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_initializing) const CircularProgressIndicator(),
          if (_error != null)
            Text(
              _error!,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            children: [
              if (!_initializing)
                FilledButton(onPressed: _initialize, child: Text(tr('Retry'))),
              if (_permissionDenied)
                OutlinedButton(
                  onPressed: openAppSettings,
                  child: const Text('Open app settings'),
                ),
              TextButton(
                onPressed: _pasteKey,
                child: Text(tr('Stream settings')),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _preview(StreamSession session, StreamSessionReadyState state) {
    final closed = state == StreamSessionReadyState.closed;
    final (label, color) = switch (state) {
      StreamSessionReadyState.open => ('LIVE', Colors.red),
      StreamSessionReadyState.connecting => ('Connecting…', Colors.orange),
      StreamSessionReadyState.closing => ('Stopping…', Colors.orange),
      StreamSessionReadyState.closed => ('Not live', Colors.grey.shade700),
    };
    return Stack(
      fit: StackFit.expand,
      children: [
        StreamSessionView(session, videoGravity: VideoGravity.resizeAspect),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: SafeArea(
            child: Row(
              children: [
                IconButton.filledTonal(
                  onPressed: closed ? () => Navigator.pop(context) : null,
                  icon: const Icon(Icons.arrow_back),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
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
                ),
                const Spacer(),
                IconButton.filledTonal(
                  tooltip: tr('Stream settings'),
                  onPressed: closed ? _pasteKey : null,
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
            child: Material(
              color: Colors.red.shade700,
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                dense: true,
                textColor: Colors.white,
                title: Text(_error!),
                trailing: IconButton(
                  color: Colors.white,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _error = null),
                ),
              ),
            ),
          ),
        Positioned(
          right: 16,
          bottom: 130,
          child: SafeArea(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: closed ? Colors.red : Colors.grey.shade800,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 16,
                ),
              ),
              onPressed: _busy ? null : () => _toggleLive(state),
              icon: Icon(closed ? Icons.wifi_tethering : Icons.stop),
              label: Text(closed ? tr('Go live') : tr('Stop')),
            ),
          ),
        ),
      ],
    );
  }
}
