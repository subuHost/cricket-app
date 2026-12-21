/// Finds a ball in the match's YouTube video.
///
/// The camera phone saves `streamStartAt` (server time) on the match when it
/// goes live, and every ball has `at`, the server time the scorer saved it.
/// A ball's place in the video is the gap between the two, opened a little
/// earlier so the clip shows the delivery and not only what came after.
abstract final class VideoLink {
  /// The scorer saves a ball after it is over, so its clip starts this many
  /// seconds before the ball's saved time.
  static const leadSeconds = 20;

  /// The YouTube video id in [url] (watch, youtu.be, live, shorts or embed
  /// links), or null if it is not a YouTube video link.
  static String? videoId(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https') return null;
    final host = uri.host.toLowerCase();
    String? id;
    if (host == 'youtu.be') {
      id = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
    } else if (host == 'youtube.com' || host.endsWith('.youtube.com')) {
      final path = uri.pathSegments;
      if (path.length == 1 && path.first == 'watch') {
        id = uri.queryParameters['v'];
      } else if (path.length >= 2 &&
          const {'live', 'shorts', 'embed'}.contains(path.first)) {
        id = path[1];
      }
    }
    return id != null && _id.hasMatch(id) ? id : null;
  }

  static final _id = RegExp(r'^[A-Za-z0-9_-]{6,20}$');

  /// Seconds into the video for a ball saved at [ballAt], or null when the
  /// video start or the ball time is unknown, or the ball was before the
  /// stream started.
  static int? secondFor({
    required DateTime? ballAt,
    required DateTime? streamStartAt,
    int lead = leadSeconds,
  }) {
    if (ballAt == null || streamStartAt == null) return null;
    final gap = ballAt.difference(streamStartAt).inSeconds;
    if (gap < 0) return null;
    return gap > lead ? gap - lead : 0;
  }

  /// A link that opens the video in [youtubeUrl] at [second], or null.
  static String? linkAt(String youtubeUrl, int second) {
    final id = videoId(youtubeUrl);
    if (id == null) return null;
    return 'https://www.youtube.com/watch?v=$id&t=${second}s';
  }

  /// The local time "16:05" or "16:05:30" on the day of [day], or null if
  /// [text] is not a valid time.
  static DateTime? timeOnDay(String text, DateTime day) {
    final match = RegExp(r'^\s*(\d{1,2})[:.](\d{2})(?:[:.](\d{2}))?\s*$')
        .firstMatch(text);
    if (match == null) return null;
    final h = int.parse(match[1]!);
    final m = int.parse(match[2]!);
    final s = int.parse(match[3] ?? '0');
    if (h > 23 || m > 59 || s > 59) return null;
    return DateTime(day.year, day.month, day.day, h, m, s);
  }

  /// A video position as a clock: "45:07" or "1:02:03".
  static String clock(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = (seconds % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
  }
}
