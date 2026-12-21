import 'dart:math' as math;

import 'package:cricket_engine/cricket_engine.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';

/// A cricket field split into the eight wagon wheel zones, seen from behind
/// the wicketkeeper (bowler at the top). Used both to pick where a shot went
/// and to show runs by zone.
class WagonWheel extends StatelessWidget {
  const WagonWheel({super.key, this.zoneRuns, this.onZone, this.size = 280});

  /// Runs in each zone (8 values) to shade and label, or null for the picker.
  final List<int>? zoneRuns;

  /// Called with the zone (1 to 8) the person tapped.
  final ValueChanged<int>? onZone;

  final double size;

  @override
  Widget build(BuildContext context) {
    final painter = _FieldPainter(
      zoneRuns: zoneRuns,
      grass: const Color(0xFF2E7D32),
      // Yellow stands out on grass in light and dark themes.
      highlight: const Color(0xFFFACC15),
      labels: [for (final n in ShotZones.names) tr(n)],
    );
    final field = CustomPaint(size: Size.square(size), painter: painter);
    if (onZone == null) return field;
    return GestureDetector(
      onTapUp: (d) {
        final c = size / 2;
        final dx = d.localPosition.dx - c;
        final dy = d.localPosition.dy - _FieldPainter.creaseY(size);
        if (math.sqrt(
              dx * dx + (d.localPosition.dy - c) * (d.localPosition.dy - c),
            ) >
            c) {
          return; // Outside the field.
        }
        onZone!(ShotZones.fromOffset(dx, dy));
      },
      child: field,
    );
  }
}

class _FieldPainter extends CustomPainter {
  _FieldPainter({
    required this.zoneRuns,
    required this.grass,
    required this.highlight,
    required this.labels,
  });

  final List<int>? zoneRuns;
  final Color grass;
  final Color highlight;
  final List<String> labels;

  /// The batter's crease sits a little below the middle of the field, so
  /// zone lines start there (as on a real wagon wheel).
  static double creaseY(double size) => size / 2 + size * 0.06;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s / 2, s / 2);
    final radius = s / 2;
    final crease = Offset(s / 2, creaseY(s));

    canvas.drawCircle(center, radius, Paint()..color = grass);
    canvas.drawCircle(
      center,
      radius * 0.55,
      Paint()
        ..color = Colors.white24
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    final runs = zoneRuns;
    final maxRuns = runs == null || runs.isEmpty ? 0 : runs.reduce(math.max);
    final clip = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    canvas.save();
    canvas.clipPath(clip);
    for (var i = 0; i < shotZoneCount; i++) {
      // Zone i spans i*45 to (i+1)*45 degrees clockwise from "up".
      final start = -math.pi / 2 + i * math.pi / 4;
      if (runs != null && maxRuns > 0 && runs[i] > 0) {
        final path = Path()
          ..moveTo(crease.dx, crease.dy)
          ..arcTo(
            Rect.fromCircle(center: crease, radius: s),
            start,
            math.pi / 4,
            false,
          )
          ..close();
        canvas.drawPath(
          path,
          Paint()
            ..color = highlight.withValues(
              alpha: 0.25 + 0.6 * runs[i] / maxRuns,
            ),
        );
      }
      final edge = crease + Offset(math.cos(start), math.sin(start)) * s;
      canvas.drawLine(
        crease,
        edge,
        Paint()
          ..color = Colors.white54
          ..strokeWidth = 1,
      );
    }
    canvas.restore();

    // Pitch.
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset(s / 2, crease.dy - s * 0.09),
        width: s * 0.05,
        height: s * 0.2,
      ),
      Paint()..color = const Color(0xFFD7C48A),
    );

    // Zone labels (and runs) in the middle of each zone.
    for (var i = 0; i < shotZoneCount; i++) {
      final mid = -math.pi / 2 + (i + 0.5) * math.pi / 4;
      final pos = crease + Offset(math.cos(mid), math.sin(mid)) * radius * 0.68;
      final text = runs == null ? labels[i] : '${runs[i]}';
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.white,
            fontSize: runs == null ? s * 0.042 : s * 0.06,
            fontWeight: FontWeight.bold,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: s * 0.3);
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.zoneRuns != zoneRuns || old.highlight != highlight;
}

/// Asks where a scoring shot went. Returns the zone (1 to 8), or null when
/// the scorer skips it.
Future<int?> showShotZonePicker(BuildContext context, {required int runs}) {
  return showModalBottomSheet<int>(
    context: context,
    // Taller than the default half screen, so the field is big enough to tap.
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$runs ${runs == 1 ? tr('run') : tr('runs')}: ${tr('where did the shot go?')}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              tr('Bowler at the top. Names are for a right-handed batter.'),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            WagonWheel(
              size: _pickerSize(MediaQuery.sizeOf(context)),
              onZone: (zone) => Navigator.pop(context, zone),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Skip')),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The biggest field that fits the screen with the sheet's text and button.
double _pickerSize(Size screen) => math.max(
  200,
  math.min(340, math.min(screen.width - 32, screen.height * 0.6)),
);
