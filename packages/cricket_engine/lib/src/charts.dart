import 'ball.dart';

/// Partnerships and chart data (Manhattan, worm, wagon wheel) for one
/// innings, worked out from its balls. Pure Dart, like the rest of the
/// engine; [MatchSnapshot] turns it into the maps saved in the scorecard.

/// Two batters at the crease together, from the moment the pair forms until
/// a wicket falls, a batter retires or the innings ends.
class Partnership {
  Partnership({
    required this.wicket,
    required this.firstId,
    required this.secondId,
  });

  /// Which wicket this stand is for: 1 for the openers, 2 after the first
  /// wicket, and so on.
  final int wicket;

  /// The batter who was at the crease first (the striker for openers).
  final String firstId;

  /// The partner; empty while a last man standing bats alone.
  final String secondId;

  /// Team runs added, extras included.
  int runs = 0;

  /// Legal balls bowled during the stand.
  int balls = 0;

  int firstRuns = 0;
  int firstBalls = 0;
  int secondRuns = 0;
  int secondBalls = 0;

  /// Still batting (no wicket or retirement ended it).
  bool unbroken = true;

  bool _has(String id) => id == firstId || id == secondId;
}

/// Everything the charts need for one innings.
class InningsCharts {
  InningsCharts(this.index);

  /// Innings number as in [Ball.innings] (0 and 1 for the main innings,
  /// 2 and up for super overs).
  final int index;

  /// Runs scored in each over (Manhattan). Index 0 is the 1st over.
  final List<int> overRuns = [];

  /// Wickets that fell in each over, same length as [overRuns].
  final List<int> overWickets = [];

  /// Partnerships in batting order.
  final List<Partnership> partnerships = [];

  /// Runs off the bat by wagon wheel zone, per batter id. Each list has
  /// [shotZoneCount] entries; index 0 is zone 1. Only shots with a zone.
  final Map<String, List<int>> zoneRuns = {};

  /// Team total at the end of each over (worm). The last entry is the
  /// total so far, even if the over is not finished.
  List<int> get worm {
    var total = 0;
    return [for (final r in overRuns) total += r];
  }

  /// Runs by zone for the whole team.
  List<int> get teamZoneRuns {
    final sum = List.filled(shotZoneCount, 0);
    for (final zones in zoneRuns.values) {
      for (var i = 0; i < shotZoneCount; i++) {
        sum[i] += zones[i];
      }
    }
    return sum;
  }

  /// Builds the charts of every innings that has balls, in innings order.
  static List<InningsCharts> fromBalls(List<Ball> balls, int ballsPerOver) {
    final sorted = [...balls]..sort((a, b) => a.seq.compareTo(b.seq));
    final byInnings = <int, _Builder>{};
    for (final ball in sorted) {
      byInnings
          .putIfAbsent(ball.innings, () => _Builder(ball.innings, ballsPerOver))
          .add(ball);
    }
    final keys = byInnings.keys.toList()..sort();
    return [for (final k in keys) byInnings[k]!.charts];
  }
}

class _Builder {
  _Builder(int index, this.ballsPerOver) : charts = InningsCharts(index);

  final InningsCharts charts;
  final int ballsPerOver;
  int _legalBalls = 0;
  int _wickets = 0;

  /// The current stand, or null after it was broken.
  Partnership? _current;

  void _ensureOver(int over) {
    while (charts.overRuns.length <= over) {
      charts.overRuns.add(0);
      charts.overWickets.add(0);
    }
  }

  /// The stand for this pair, starting a new one when the pair changed.
  Partnership _standFor(String a, String b) {
    final c = _current;
    if (c != null && c._has(a) && c._has(b)) return c;
    if (c != null) c.unbroken = false;
    final p = Partnership(wicket: _wickets + 1, firstId: a, secondId: b);
    charts.partnerships.add(p);
    return _current = p;
  }

  void add(Ball ball) {
    // The over this ball belongs to: legal balls before it decide.
    final over = _legalBalls ~/ ballsPerOver;
    final wicket = ball.wicket;
    final isWicket = wicket != null && wicket.kind.countsAsWicket;

    if (ball.isEvent) {
      // A retirement between balls ends the stand.
      if (isWicket) {
        _ensureOver(over);
        charts.overWickets[over]++;
        _wickets++;
      }
      _endStand();
      return;
    }

    _ensureOver(over);
    charts.overRuns[over] += ball.totalRuns;
    if (isWicket) charts.overWickets[over]++;

    final stand = _standFor(ball.strikerId, ball.nonStrikerId);
    stand.runs += ball.totalRuns;
    final faced = ball.facedByStriker ? 1 : 0;
    if (ball.strikerId == stand.firstId) {
      stand.firstRuns += ball.batRuns;
      stand.firstBalls += faced;
    } else {
      stand.secondRuns += ball.batRuns;
      stand.secondBalls += faced;
    }
    if (ball.isLegal) {
      stand.balls++;
      _legalBalls++;
    }

    final zone = ball.shotZone;
    if (zone != null && ball.batRuns > 0) {
      charts.zoneRuns.putIfAbsent(
        ball.strikerId,
        () => List.filled(shotZoneCount, 0),
      )[zone - 1] += ball.batRuns;
    }

    if (wicket != null) {
      if (isWicket) _wickets++;
      _endStand();
    }
  }

  void _endStand() {
    _current?.unbroken = false;
    _current = null;
  }
}
