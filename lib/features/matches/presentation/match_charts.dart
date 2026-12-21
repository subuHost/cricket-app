import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/features/matches/presentation/wagon_wheel.dart';

enum _Chart { manhattan, worm, wagon }

/// Manhattan, worm and wagon wheel for a match, drawn from the chart lists
/// in the scorecard snapshot (`overRuns`, `overWickets`, `wagon`), so
/// viewers need no extra reads.
class MatchCharts extends StatefulWidget {
  const MatchCharts({super.key, required this.innings});

  /// The scorecard's innings maps.
  final List<Map<String, dynamic>> innings;

  @override
  State<MatchCharts> createState() => _MatchChartsState();
}

class _MatchChartsState extends State<MatchCharts> {
  _Chart _chart = _Chart.manhattan;
  int _innings = 0;

  /// Row of the batter shown on the wagon wheel, or null for the whole
  /// team. An index, because two quick-match players can share a name.
  int? _batter;

  static List<int> _ints(Object? v) => [
    for (final x in (v as List?) ?? const []) (x as num).toInt(),
  ];

  @override
  Widget build(BuildContext context) {
    final innings = widget.innings.where((i) => i['overRuns'] is List).toList();
    if (innings.isEmpty) return const SizedBox.shrink();
    final selectedIndex = math.min(_innings, innings.length - 1);
    final selected = innings[selectedIndex];
    final text = Theme.of(context).textTheme;

    Widget inningsPicker() => Wrap(
      spacing: 8,
      children: [
        for (var i = 0; i < innings.length; i++)
          ChoiceChip(
            label: Text('${innings[i]['team']}'),
            selected: i == selectedIndex,
            onSelected: (_) => setState(() {
              _innings = i;
              _batter = null;
            }),
          ),
      ],
    );

    final Widget chart;
    switch (_chart) {
      case _Chart.manhattan:
        chart = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            inningsPicker(),
            const SizedBox(height: 8),
            _BarChart(
              runs: _ints(selected['overRuns']),
              wickets: _ints(selected['overWickets']),
              color: Theme.of(context).colorScheme.primary,
            ),
            Text(
              tr('Runs in each over. Red dots are wickets.'),
              style: text.bodySmall,
            ),
          ],
        );
      case _Chart.worm:
        // The two main innings (super overs are a single over each).
        final main = widget.innings
            .where((i) => i['overRuns'] is List && i['superOver'] == null)
            .take(2)
            .toList();
        final colors = [Theme.of(context).colorScheme.primary, Colors.orange];
        chart = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WormChart(
              lines: [for (final i in main) _ints(i['overRuns'])],
              wickets: [for (final i in main) _ints(i['overWickets'])],
              colors: colors,
            ),
            Wrap(
              spacing: 16,
              children: [
                for (var i = 0; i < main.length; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 12, height: 12, color: colors[i]),
                      const SizedBox(width: 6),
                      Text('${main[i]['team']}', style: text.bodySmall),
                    ],
                  ),
              ],
            ),
            Text(
              tr('Team total after each over. Dots are wickets.'),
              style: text.bodySmall,
            ),
          ],
        );
      case _Chart.wagon:
        final rows = [
          for (final raw in (selected['wagon'] as List?) ?? const [])
            Map<String, dynamic>.from(raw as Map),
        ];
        final zones = List.filled(8, 0);
        final batter = _batter != null && _batter! < rows.length
            ? _batter
            : null;
        for (var b = 0; b < rows.length; b++) {
          if (batter != null && b != batter) continue;
          final z = _ints(rows[b]['zones']);
          for (var i = 0; i < math.min(8, z.length); i++) {
            zones[i] += z[i];
          }
        }
        chart = Column(
          children: [
            inningsPicker(),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  tr('No shot directions were recorded for this innings.'),
                ),
              )
            else ...[
              DropdownButton<int?>(
                value: batter,
                items: [
                  DropdownMenuItem(value: null, child: Text(tr('All batters'))),
                  for (var b = 0; b < rows.length; b++)
                    DropdownMenuItem(
                      value: b,
                      child: Text('${rows[b]['name']}'),
                    ),
                ],
                onChanged: (v) => setState(() => _batter = v),
              ),
              LayoutBuilder(
                builder: (context, c) => WagonWheel(
                  zoneRuns: zones,
                  size: math.min(c.maxWidth, 300),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                tr('Runs off the bat in each part of the ground.'),
                style: text.bodySmall,
              ),
            ],
          ],
        );
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Charts'), style: text.titleMedium),
            const SizedBox(height: 8),
            SegmentedButton<_Chart>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _Chart.manhattan,
                  label: Text(tr('Manhattan')),
                ),
                ButtonSegment(value: _Chart.worm, label: Text(tr('Worm'))),
                ButtonSegment(
                  value: _Chart.wagon,
                  label: Text(tr('Wagon wheel')),
                ),
              ],
              selected: {_chart},
              onSelectionChanged: (s) => setState(() => _chart = s.first),
            ),
            const SizedBox(height: 12),
            chart,
          ],
        ),
      ),
    );
  }
}

/// Manhattan: one bar per over with the over's runs on top.
class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.runs,
    required this.wickets,
    required this.color,
  });

  final List<int> runs;
  final List<int> wickets;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 180,
    child: CustomPaint(
      painter: _BarPainter(
        runs,
        wickets,
        color,
        Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  _BarPainter(this.runs, this.wickets, this.color, this.ink);

  final List<int> runs;
  final List<int> wickets;
  final Color color;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (runs.isEmpty) return;
    const bottom = 16.0, top = 14.0;
    final h = size.height - bottom - top;
    final maxRuns = math.max(6, runs.reduce(math.max));
    final slot = size.width / runs.length;
    final barW = math.max(2.0, slot * 0.7);
    final bar = Paint()..color = color;
    final dot = Paint()..color = Colors.red;
    final every = (runs.length / 10).ceil();
    for (var i = 0; i < runs.length; i++) {
      final x = i * slot + (slot - barW) / 2;
      final bh = h * runs[i] / maxRuns;
      canvas.drawRect(Rect.fromLTWH(x, top + h - bh, barW, bh), bar);
      final w = i < wickets.length ? wickets[i] : 0;
      for (var k = 0; k < w; k++) {
        canvas.drawCircle(
          Offset(x + barW / 2, top + h - bh - 5 - k * 9),
          4,
          dot,
        );
      }
      if (i % every == 0 || i == runs.length - 1) {
        _label(canvas, '${i + 1}', Offset(x + barW / 2, size.height - 7), ink);
      }
      if (runs.length <= 20 && runs[i] > 0 && w == 0) {
        _label(
          canvas,
          '${runs[i]}',
          Offset(x + barW / 2, top + h - bh - 7),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.runs != runs || old.wickets != wickets || old.color != color;
}

/// Worm: running total after each over, one line per innings.
class _WormChart extends StatelessWidget {
  const _WormChart({
    required this.lines,
    required this.wickets,
    required this.colors,
  });

  final List<List<int>> lines;
  final List<List<int>> wickets;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 200,
    child: CustomPaint(
      painter: _WormPainter(
        lines,
        wickets,
        colors,
        Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

class _WormPainter extends CustomPainter {
  _WormPainter(this.lines, this.wickets, this.colors, this.ink);

  final List<List<int>> lines;
  final List<List<int>> wickets;
  final List<Color> colors;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final totals = [
      for (final l in lines)
        () {
          var t = 0;
          return [0, for (final r in l) t += r];
        }(),
    ];
    if (totals.every((t) => t.length < 2)) return;
    const left = 30.0, bottom = 16.0, top = 8.0;
    final w = size.width - left - 4;
    final h = size.height - bottom - top;
    final overs = totals.map((t) => t.length - 1).reduce(math.max);
    final maxRuns = math.max(10, totals.map((t) => t.last).reduce(math.max));
    Offset at(int over, int runs) =>
        Offset(left + w * over / overs, top + h - h * runs / maxRuns);

    final axis = Paint()
      ..color = ink.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(left, top), Offset(left, top + h), axis);
    canvas.drawLine(Offset(left, top + h), Offset(left + w, top + h), axis);
    _label(canvas, '$maxRuns', Offset(left / 2, top + 4), ink);
    _label(canvas, '0', Offset(left / 2, top + h), ink);
    _label(canvas, '$overs', Offset(left + w, size.height - 7), ink);

    for (var k = 0; k < totals.length; k++) {
      final t = totals[k];
      final paint = Paint()
        ..color = colors[k % colors.length]
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(at(0, 0).dx, at(0, 0).dy);
      for (var i = 1; i < t.length; i++) {
        final p = at(i, t[i]);
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, paint);
      final wk = wickets[k];
      for (var i = 0; i < wk.length && i + 1 < t.length; i++) {
        if (wk[i] > 0) {
          canvas.drawCircle(
            at(i + 1, t[i + 1]),
            4,
            Paint()..color = colors[k % colors.length],
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_WormPainter old) =>
      old.lines != lines || old.colors != colors;
}

void _label(Canvas canvas, String text, Offset center, Color color) {
  final tp = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(color: color, fontSize: 10),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
}

/// Partnerships of one innings as rows with a split bar (each batter's
/// share of the runs off the bat).
class PartnershipList extends StatelessWidget {
  const PartnershipList({super.key, required this.partnerships});

  final List<Map<String, dynamic>> partnerships;

  static String _ord(int n) {
    if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
    return switch (n % 10) {
      1 => '${n}st',
      2 => '${n}nd',
      3 => '${n}rd',
      _ => '${n}th',
    };
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    int n(Object? v) => (v as num?)?.toInt() ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Partnerships'), style: text.titleSmall),
        for (final p in partnerships)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_ord(n(p['wicket']))} ${tr('wkt')}',
                        style: text.bodySmall,
                      ),
                    ),
                    Text(
                      '${n(p['runs'])} (${n(p['balls'])})'
                      '${p['unbroken'] == true ? ' *' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${p['a']} ${n(p['aRuns'])} (${n(p['aBalls'])})',
                        style: text.bodySmall,
                      ),
                    ),
                    if ('${p['b'] ?? ''}'.isNotEmpty)
                      Text(
                        '${p['b']} ${n(p['bRuns'])} (${n(p['bBalls'])})',
                        style: text.bodySmall,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: SizedBox(
                    height: 6,
                    child: Row(
                      children: [
                        Expanded(
                          flex: math.max(1, n(p['aRuns'])),
                          child: ColoredBox(color: scheme.primary),
                        ),
                        Expanded(
                          flex: math.max(1, n(p['bRuns'])),
                          child: ColoredBox(color: scheme.tertiary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
