// Points table and net run rate (NRR) for a tournament. Pure Dart, tested.
//
// NRR = (runs scored / overs faced) - (runs conceded / overs bowled).
// When a team is bowled out, it counts as having faced its full quota of
// overs, which is the standard ICC rule. Super overs are not counted, and in
// a revised chase both sides use the chase's overs (see MatchSnapshot).

class InningsSummary {
  const InningsSummary({
    required this.teamId,
    required this.runs,
    required this.wickets,
    required this.legalBalls,
    required this.allOut,
    this.quotaBalls,
  });

  final String teamId;
  final int runs;
  final int wickets;
  final int legalBalls;
  final bool allOut;

  /// Legal balls this side was allowed (differs from the match's overs when
  /// the chase was revised). Null in matches saved before version 1.3.
  final int? quotaBalls;

  Map<String, dynamic> toMap() => {
    'teamId': teamId,
    'runs': runs,
    'wickets': wickets,
    'legalBalls': legalBalls,
    'allOut': allOut,
    if (quotaBalls != null) 'quotaBalls': quotaBalls,
  };

  static InningsSummary fromMap(Map<String, dynamic> m) => InningsSummary(
    teamId: m['teamId'] as String,
    runs: (m['runs'] as num).toInt(),
    wickets: (m['wickets'] as num).toInt(),
    legalBalls: (m['legalBalls'] as num).toInt(),
    allOut: m['allOut'] as bool? ?? false,
    quotaBalls: (m['quotaBalls'] as num?)?.toInt(),
  );
}

class CompletedMatch {
  const CompletedMatch({
    required this.teamAId,
    required this.teamBId,
    required this.maxLegalBalls,
    required this.innings,
    this.winnerTeamId,
    this.isTie = false,
    this.noResult = false,
  });

  final String teamAId;
  final String teamBId;
  final int maxLegalBalls;
  final List<InningsSummary> innings;
  final String? winnerTeamId;
  final bool isTie;
  final bool noResult;
}

class PointsRow {
  PointsRow(this.teamId);

  final String teamId;
  int played = 0;
  int won = 0;
  int lost = 0;
  int tied = 0;
  int noResult = 0;
  int points = 0;
  int runsFor = 0;
  int ballsFaced = 0;
  int runsAgainst = 0;
  int ballsBowled = 0;

  /// Net run rate per over, using 6-ball overs.
  double get netRunRate {
    if (ballsFaced == 0 || ballsBowled == 0) return 0;
    return runsFor * 6 / ballsFaced - runsAgainst * 6 / ballsBowled;
  }
}

class PointsTable {
  static const pointsForWin = 2;
  static const pointsForTie = 1;

  static List<PointsRow> build(
    Iterable<String> teamIds,
    Iterable<CompletedMatch> matches,
  ) {
    final rows = {for (final id in teamIds) id: PointsRow(id)};

    for (final m in matches) {
      final a = rows.putIfAbsent(m.teamAId, () => PointsRow(m.teamAId));
      final b = rows.putIfAbsent(m.teamBId, () => PointsRow(m.teamBId));
      a.played++;
      b.played++;

      if (m.noResult) {
        a.noResult++;
        b.noResult++;
        a.points += pointsForTie;
        b.points += pointsForTie;
        continue; // No-result matches do not count towards NRR.
      }
      if (m.isTie) {
        a.tied++;
        b.tied++;
        a.points += pointsForTie;
        b.points += pointsForTie;
      } else if (m.winnerTeamId != null) {
        final winner = rows[m.winnerTeamId]!;
        final loser = identical(winner, a) ? b : a;
        winner.won++;
        winner.points += pointsForWin;
        loser.lost++;
      }

      for (final inn in m.innings) {
        final batting = rows[inn.teamId]!;
        final bowling = identical(batting, a) ? b : a;
        final balls = inn.allOut
            ? (inn.quotaBalls ?? m.maxLegalBalls)
            : inn.legalBalls;
        batting.runsFor += inn.runs;
        batting.ballsFaced += balls;
        bowling.runsAgainst += inn.runs;
        bowling.ballsBowled += balls;
      }
    }

    final list = rows.values.toList()
      ..sort((x, y) {
        final byPoints = y.points.compareTo(x.points);
        if (byPoints != 0) return byPoints;
        return y.netRunRate.compareTo(x.netRunRate);
      });
    return list;
  }
}
