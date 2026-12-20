import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../scoring/test_score.dart';

/// Draws the score bar shown on top of the live video as a PNG image.
///
/// The streaming library composites images onto the video, so every time the
/// score changes we draw a fresh PNG and hand it to the stream.
class ScoreBarRenderer {
  static const int width = 1240;
  static const int height = 84;

  static Future<Uint8List> render(TestScore score) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Background bar.
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      const Radius.circular(14),
    );
    canvas.drawRRect(bar, Paint()..color = const Color(0xE6101828));

    // Team block on the left.
    final teamBlock = RRect.fromRectAndCorners(
      Rect.fromLTWH(0, 0, 300, height.toDouble()),
      topLeft: const Radius.circular(14),
      bottomLeft: const Radius.circular(14),
    );
    canvas.drawRRect(teamBlock, Paint()..color = const Color(0xFF1E6F3E));

    _text(
      canvas,
      '${score.battingTeam.toUpperCase()} v ${score.bowlingTeam.toUpperCase()}',
      const Offset(20, 0),
      maxWidth: 270,
      size: 28,
      weight: FontWeight.w700,
    );

    // Score and overs.
    _text(
      canvas,
      '${score.runs}/${score.wickets}',
      const Offset(320, 0),
      maxWidth: 200,
      size: 46,
      weight: FontWeight.w800,
    );
    _text(
      canvas,
      'Overs ${score.overs}',
      const Offset(520, 0),
      maxWidth: 200,
      size: 28,
      color: const Color(0xFFCBD5E1),
    );

    // Recent balls on the right, as small circles.
    var x = width - 20 - 6 * 62.0;
    for (final ball in score.recentBalls) {
      final color = switch (ball) {
        'W' => const Color(0xFFDC2626),
        '4' => const Color(0xFF2563EB),
        '6' => const Color(0xFF7C3AED),
        _ => const Color(0xFF334155),
      };
      canvas.drawCircle(
        Offset(x + 27, height / 2),
        27,
        Paint()..color = color,
      );
      _text(
        canvas,
        ball,
        Offset(x, 0),
        maxWidth: 54,
        size: ball.length > 1 ? 20 : 26,
        weight: FontWeight.w700,
        align: TextAlign.center,
      );
      x += 62;
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// Draws one line of text vertically centred in the bar.
  static void _text(
    Canvas canvas,
    String text,
    Offset origin, {
    required double maxWidth,
    required double size,
    FontWeight weight = FontWeight.w500,
    Color color = Colors.white,
    TextAlign align = TextAlign.left,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(minWidth: align == TextAlign.center ? maxWidth : 0, maxWidth: maxWidth);
    painter.paint(
      canvas,
      Offset(origin.dx, origin.dy + (height - painter.height) / 2),
    );
    painter.dispose();
  }
}
