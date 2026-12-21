import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/streaming/domain/video_link.dart';

/// Opens [url] (a ball's moment in the match video) in the YouTube app or
/// the browser.
Future<void> openVideoLink(BuildContext context, String url) async {
  final ok = await launchUrl(
    Uri.parse(url),
    mode: LaunchMode.externalApplication,
  ).catchError((Object _) => false);
  if (!ok && context.mounted) {
    showMessage(context, tr('Could not open the video'));
  }
}

/// Lets the organiser, scorer or camera phone set when the match video
/// started, so each ball opens at the right moment. The camera phone saves
/// it by itself when it goes live; this is for a stream from another app
/// or to fix the timing.
class VideoSyncDialog extends StatefulWidget {
  const VideoSyncDialog({super.key, required this.match});

  final CricketMatch match;

  static Future<void> show(BuildContext context, CricketMatch match) =>
      showDialog<void>(
        context: context,
        builder: (_) => VideoSyncDialog(match: match),
      );

  @override
  State<VideoSyncDialog> createState() => _VideoSyncDialogState();
}

class _VideoSyncDialogState extends State<VideoSyncDialog> {
  late final _time = TextEditingController(
    text: _format(widget.match.streamStartAt?.toLocal()),
  );
  bool _busy = false;
  String? _error;

  /// The day the video started on: the saved start, else the match day,
  /// else today.
  DateTime get _day =>
      (widget.match.streamStartAt ?? widget.match.scheduledAt ?? DateTime.now())
          .toLocal();

  static String _format(DateTime? t) {
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  void _shift(int seconds) {
    final current = VideoLink.timeOnDay(_time.text, _day) ?? DateTime.now();
    setState(() {
      _time.text = _format(current.add(Duration(seconds: seconds)));
      _error = null;
    });
  }

  Future<void> _save(DateTime? at) async {
    setState(() => _busy = true);
    final ok = await runSafely(
      context,
      () => context
          .read(matchRepositoryProvider)
          .setStreamStart(widget.match.id, at),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Video sync')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'The time the YouTube video started, so each ball opens at '
                'its moment in the video. The camera phone saves it when it '
                'goes live.',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _time,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: tr('Video started at (hh:mm:ss)'),
                errorText: _error,
              ),
              onChanged: (_) => setState(() => _error = null),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                ActionChip(
                  label: Text(tr('Now')),
                  onPressed: () => setState(() {
                    _time.text = _format(DateTime.now());
                    _error = null;
                  }),
                ),
                ActionChip(
                  label: const Text('−10 s'),
                  onPressed: () => _shift(-10),
                ),
                ActionChip(
                  label: const Text('+10 s'),
                  onPressed: () => _shift(10),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'If the video opens after the ball was bowled, set a later '
                'time. If it opens too early, set an earlier time.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        if (widget.match.streamStartAt != null)
          TextButton(
            onPressed: _busy ? null : () => _save(null),
            child: Text(tr('Clear')),
          ),
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: _busy
              ? null
              : () {
                  final at = VideoLink.timeOnDay(_time.text, _day);
                  if (at == null) {
                    setState(() => _error = tr('Use a time like 16:05:30'));
                    return;
                  }
                  _save(at);
                },
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}
