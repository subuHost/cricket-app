import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/streaming/domain/video_link.dart';

void main() {
  group('VideoLink.videoId', () {
    test('reads the usual YouTube links', () {
      const id = 'dQw4w9WgXcQ';
      for (final url in [
        'https://www.youtube.com/watch?v=$id',
        'https://youtube.com/watch?v=$id&feature=share',
        'https://m.youtube.com/watch?v=$id',
        'https://youtu.be/$id?si=abc',
        'https://www.youtube.com/live/$id?si=abc',
        'https://www.youtube.com/shorts/$id',
        'https://www.youtube.com/embed/$id',
        '  https://youtu.be/$id  ',
      ]) {
        expect(VideoLink.videoId(url), id, reason: url);
      }
    });

    test('rejects other links', () {
      for (final url in [
        '',
        'http://youtu.be/dQw4w9WgXcQ',
        'https://www.youtube.com/@channel',
        'https://www.youtube.com/watch',
        'https://evilyoutube.com/watch?v=dQw4w9WgXcQ',
        'https://youtu.be/<script>',
        'javascript:alert(1)',
      ]) {
        expect(VideoLink.videoId(url), isNull, reason: url);
      }
    });
  });

  group('VideoLink.secondFor', () {
    final start = DateTime.utc(2026, 12, 21, 10);

    test('starts the clip a little before the ball was saved', () {
      expect(
        VideoLink.secondFor(
          ballAt: start.add(const Duration(minutes: 5)),
          streamStartAt: start,
        ),
        300 - VideoLink.leadSeconds,
      );
    });

    test('never goes before the start of the video', () {
      expect(
        VideoLink.secondFor(
          ballAt: start.add(const Duration(seconds: 5)),
          streamStartAt: start,
        ),
        0,
      );
    });

    test('has no link for balls before the stream or without times', () {
      expect(
        VideoLink.secondFor(
          ballAt: start.subtract(const Duration(seconds: 1)),
          streamStartAt: start,
        ),
        isNull,
      );
      expect(VideoLink.secondFor(ballAt: null, streamStartAt: start), isNull);
      expect(VideoLink.secondFor(ballAt: start, streamStartAt: null), isNull);
    });
  });

  test('linkAt opens the video at a second', () {
    expect(
      VideoLink.linkAt('https://youtu.be/dQw4w9WgXcQ', 754),
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=754s',
    );
    expect(VideoLink.linkAt('https://example.com/v', 10), isNull);
  });

  test('clock formats video positions', () {
    expect(VideoLink.clock(0), '0:00');
    expect(VideoLink.clock(65), '1:05');
    expect(VideoLink.clock(3723), '1:02:03');
  });

  group('VideoLink.timeOnDay', () {
    final day = DateTime(2026, 12, 21, 8, 30);

    test('reads hours, minutes and optional seconds', () {
      expect(
        VideoLink.timeOnDay('16:05:30', day),
        DateTime(2026, 12, 21, 16, 5, 30),
      );
      expect(VideoLink.timeOnDay(' 9:05 ', day), DateTime(2026, 12, 21, 9, 5));
      expect(
        VideoLink.timeOnDay('9.05.07', day),
        DateTime(2026, 12, 21, 9, 5, 7),
      );
    });

    test('rejects anything else', () {
      for (final text in ['', '25:00', '10:60', '10:00:61', 'ten', '10']) {
        expect(VideoLink.timeOnDay(text, day), isNull, reason: text);
      }
    });
  });

  group('CricketMatch video links', () {
    final start = DateTime.utc(2026, 12, 21, 10);
    CricketMatch match({
      String url = 'https://youtu.be/dQw4w9WgXcQ',
      DateTime? at,
    }) => CricketMatch(
      id: 'm1',
      code: '123456',
      ownerId: 'o',
      teamA: const TeamRef(id: 'a', name: 'A', shortName: 'A'),
      teamB: const TeamRef(id: 'b', name: 'B', shortName: 'B'),
      youtubeUrl: url,
      streamStartAt: at,
    );
    Ball ball(DateTime? at) => Ball(
      seq: 1,
      innings: 0,
      strikerId: 's',
      nonStrikerId: 'n',
      bowlerId: 'b',
      at: at,
    );

    test('links a ball to its moment in the video', () {
      final m = match(at: start);
      final b = ball(start.add(const Duration(minutes: 10)));
      expect(m.hasVideoLinks, isTrue);
      expect(m.videoSecondFor(b), 600 - VideoLink.leadSeconds);
      expect(
        m.videoLinkFor(b),
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=580s',
      );
    });

    test('has no links without a start time or a YouTube video', () {
      final b = ball(start.add(const Duration(minutes: 10)));
      expect(match().videoLinkFor(b), isNull);
      expect(match(url: '', at: start).videoLinkFor(b), isNull);
      expect(match(at: start).videoLinkFor(ball(null)), isNull);
    });
  });
}
