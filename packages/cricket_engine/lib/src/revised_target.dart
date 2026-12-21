import 'dart:math' as math;

/// A simple, open "par score" model for rain- or time-shortened chases.
///
/// The official DLS method uses licensed tables, so this is our own estimate
/// and the app labels it "revised target" and lets the scorer change it.
///
/// It follows the same idea as DLS: a side's run-scoring "resources" depend
/// on the overs it has left and the wickets it still has. Resources for `u`
/// overs left with wicket strength `f` (1.0 with all wickets in hand) are
///
///     R(u, f) = f * (1 - e^(-k * u / f))
///
/// so a side with fewer wickets gets less out of the same overs, and the last
/// overs of a long innings are worth less than the first overs of a short
/// one (short games are scored faster). The revised target is
///
///     floor(first innings runs * chase resources / first innings resources) + 1
class RevisedTarget {
  /// How quickly resources build per over. Tuned so a 20-over innings with
  /// no wickets lost has about 60% of the resources of a 50-over one
  /// (published DLS tables give about 57%).
  static const k = 0.035;

  /// Batting strength left after 0..10 wickets on an 11-player side.
  static const _strength = [
    1.0,
    0.93,
    0.85,
    0.75,
    0.64,
    0.52,
    0.40,
    0.29,
    0.19,
    0.10,
    0.0,
  ];

  /// Strength left with [wicketsLost] of [maxWickets] down. Smaller sides
  /// (local 6- or 8-a-side games) are scaled onto the 10-wicket curve.
  static double strength(int wicketsLost, int maxWickets) {
    if (maxWickets <= 0) return 0;
    final x = (wicketsLost.clamp(0, maxWickets)) * 10 / maxWickets;
    final i = x.floor();
    if (i >= 10) return 0;
    final t = x - i;
    return _strength[i] * (1 - t) + _strength[i + 1] * t;
  }

  /// Resources for [ballsLeft] with [wicketsLost] of [maxWickets] down.
  static double resources(
    int ballsLeft,
    int wicketsLost,
    int maxWickets, {
    int ballsPerOver = 6,
  }) {
    final f = strength(wicketsLost, maxWickets);
    if (f <= 0 || ballsLeft <= 0) return 0;
    final overs = ballsLeft / ballsPerOver;
    return f * (1 - math.exp(-k * overs / f));
  }

  /// The target for a chase cut from [originalOvers] to [revisedOvers].
  ///
  /// [firstInningsRuns] in [firstInningsOvers] (the overs the side batting
  /// first was allowed). If the chase was stopped part way, pass the
  /// [ballsBowled] and [wicketsLost] at the stoppage; the resources lost
  /// are the overs taken away at that point.
  static int calculate({
    required int firstInningsRuns,
    required int firstInningsOvers,
    required int originalOvers,
    required int revisedOvers,
    required int maxWickets,
    int ballsBowled = 0,
    int wicketsLost = 0,
    int ballsPerOver = 6,
  }) {
    double r(int balls, int wickets) =>
        resources(balls, wickets, maxWickets, ballsPerOver: ballsPerOver);
    final r1 = r(firstInningsOvers * ballsPerOver, 0);
    final before = math.max(0, originalOvers * ballsPerOver - ballsBowled);
    final after = math.max(0, revisedOvers * ballsPerOver - ballsBowled);
    final lost = r(before, wicketsLost) - r(after, wicketsLost);
    final r2 = r(originalOvers * ballsPerOver, 0) - lost;
    if (r1 <= 0) return firstInningsRuns + 1;
    // Only reduce: more resources than the side batting first never raises
    // the target in a local game.
    final ratio = math.min(1.0, r2 / r1);
    return (firstInningsRuns * ratio).floor() + 1;
  }
}
