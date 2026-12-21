import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Draws the score bar shown on top of the live video as a PNG image.
///
/// The streaming library composites images onto the video, so every time the
/// score changes we draw a fresh PNG and hand it to the stream. [live] is the
/// `live` map from the match document.
class ScoreBarRenderer {
  static const int width = 1240;
  static const int height = 96;

  static Future<Uint8List> render(
    Map<String, dynamic> live, {
    String sponsor = '',
    String sponsorLogo = '',
  }) async {
    ui.Image? logo;
    if (sponsorLogo.isNotEmpty) {
      try {
        final codec = await ui.instantiateImageCodec(base64Decode(sponsorLogo));
        logo = (await codec.getNextFrame()).image;
      } catch (_) {
        logo = null;
      }
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const h = 96.0;
    final w = width.toDouble();

    // Background.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, w, h),
        const Radius.circular(14),
      ),
      Paint()..color = const Color(0xE6101828),
    );

    final batting = '${live['battingTeam'] ?? ''}';
    final bowling = '${live['bowlingTeam'] ?? ''}';
    final hasScore = live.isNotEmpty;

    // Team block.
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(0, 0, 210, h),
        topLeft: const Radius.circular(14),
        bottomLeft: const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFF1E6F3E),
    );
    _text(
      canvas,
      hasScore ? '$batting v $bowling' : 'LIVE',
      16,
      10,
      maxWidth: 180,
      size: 26,
      weight: FontWeight.w800,
    );
    var sponsorX = 16.0;
    if (logo != null) {
      // Sponsor logo, fitted into a 34 px box.
      final scale = 34 / (logo.width > logo.height ? logo.width : logo.height);
      final lw = logo.width * scale;
      final lh = logo.height * scale;
      canvas.drawImageRect(
        logo,
        Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
        Rect.fromLTWH(16, 52 + (34 - lh) / 2, lw, lh),
        Paint()..filterQuality = FilterQuality.medium,
      );
      sponsorX = 16 + lw + 8;
    }
    _text(
      canvas,
      sponsor.isNotEmpty ? sponsor : 'Cricket App',
      sponsorX,
      56,
      maxWidth: 196 - sponsorX,
      size: 18,
      color: const Color(0xFFD1FAE5),
    );

    if (hasScore) {
      // Score.
      _text(
        canvas,
        '${live['runs']}/${live['wickets']}',
        228,
        4,
        maxWidth: 170,
        size: 46,
        weight: FontWeight.w800,
      );
      _text(
        canvas,
        '${live['overs']} ov',
        228,
        60,
        maxWidth: 170,
        size: 20,
        color: const Color(0xFFCBD5E1),
      );

      // Batters.
      String batter(Object? raw, bool onStrike) {
        if (raw == null) return '';
        final b = Map<String, dynamic>.from(raw as Map);
        return '${b['name']}${onStrike ? '*' : ''}  ${b['runs']} (${b['balls']})';
      }

      _text(
        canvas,
        batter(live['striker'], true),
        410,
        12,
        maxWidth: 300,
        size: 24,
        weight: FontWeight.w700,
      );
      _text(
        canvas,
        batter(live['nonStriker'], false),
        410,
        54,
        maxWidth: 300,
        size: 22,
        color: const Color(0xFFCBD5E1),
      );

      // Bowler and status.
      final bowlerMap = live['bowler'] as Map?;
      final bowler = bowlerMap == null
          ? ''
          : '${bowlerMap['name']}  ${bowlerMap['figures']}';
      _text(
        canvas,
        bowler,
        720,
        12,
        maxWidth: 270,
        size: 22,
        weight: FontWeight.w600,
      );
      _text(
        canvas,
        '${live['status'] ?? ''}',
        720,
        54,
        maxWidth: 270,
        size: 20,
        color: const Color(0xFFFDE68A),
      );

      // This over (last six).
      final balls = ((live['thisOver'] as List?) ?? const [])
          .map((e) => '$e')
          .toList();
      final shown = balls.length > 6 ? balls.sublist(balls.length - 6) : balls;
      var x = 1000.0;
      for (final ball in shown) {
        final isWicket = ball.contains('W') && !ball.contains('Wd');
        final color = isWicket
            ? const Color(0xFFDC2626)
            : ball == '4'
            ? const Color(0xFF2563EB)
            : ball == '6'
            ? const Color(0xFF7C3AED)
            : const Color(0xFF334155);
        canvas.drawCircle(Offset(x + 18, h / 2), 18, Paint()..color = color);
        _text(
          canvas,
          ball,
          x,
          h / 2 - 12,
          maxWidth: 36,
          size: ball.length > 2 ? 12 : 18,
          weight: FontWeight.w700,
          align: TextAlign.center,
        );
        x += 39;
      }
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    image.dispose();
    logo?.dispose();
    return bytes!.buffer.asUint8List();
  }

  static void _text(
    Canvas canvas,
    String text,
    double x,
    double y, {
    required double maxWidth,
    required double size,
    FontWeight weight = FontWeight.w500,
    Color color = Colors.white,
    TextAlign align = TextAlign.left,
  }) {
    final painter =
        TextPainter(
          text: TextSpan(
            text: text,
            style: TextStyle(color: color, fontSize: size, fontWeight: weight),
          ),
          textAlign: align,
          textDirection: TextDirection.ltr,
          maxLines: 1,
          ellipsis: '…',
        )..layout(
          minWidth: align == TextAlign.center ? maxWidth : 0,
          maxWidth: maxWidth,
        );
    painter.paint(canvas, Offset(x, y));
    painter.dispose();
  }
}
