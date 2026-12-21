import 'awards.dart';
import 'engine.dart';
import 'points_table.dart';

/// Turns the engine's [MatchState] into the plain maps stored on the match
/// document, so viewers, the camera phone and the web scorecard only need to
/// read one document (one Firestore read per ball).
class MatchSnapshot {
  MatchSnapshot({
    required this.state,
    required this.names,
    required this.teamNames,
    required this.teamShortNames,
    this.squads = const {},
  });

  final MatchState state;

  /// Playing XI of each team (team id -> player ids). Every player in an XI
  /// gets a stats row, so a match counts for players who didn't bat or bowl.
  final Map<String, List<String>> squads;
  final Map<String, String> names;
  final Map<String, String> teamNames;
  final Map<String, String> teamShortNames;

  String _name(String? id) => id == null ? '' : (names[id] ?? 'Player');

  String _resolve(String text) => text
      .replaceAllMapped(
        RegExp(r'\{([^}]*)\}'),
        (m) => m[1]!.isEmpty ? '' : _name(m[1]),
      )
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  int get _bpo => state.config.ballsPerOver;

  String get resultText {
    final r = state.result;
    if (r == null) return '';
    if (r.isTie) return 'Match tied';
    return '${teamNames[r.winnerTeamId]} won by ${r.margin}';
  }

  /// One-line status shown under the score, e.g. "Need 24 from 18 balls".
  String get statusText {
    if (state.isComplete) return resultText;
    final c = state.current;
    if (c == null) return '';
    if (state.awaitingSecondInnings) {
      return '${teamNames[state.innings[0].bowlingTeamId]} need ${state.innings[0].runs + 1} to win';
    }
    if (c.index == 1) {
      final need = state.runsNeeded ?? 0;
      final balls = state.ballsRemaining ?? 0;
      return 'Need $need from $balls ball${balls == 1 ? '' : 's'}';
    }
    return 'CRR ${state.currentRunRate.toStringAsFixed(2)}';
  }

  Map<String, dynamic> buildLive() {
    final c = state.current;
    if (c == null) return {};
    Map<String, dynamic>? batter(String? id) {
      if (id == null) return null;
      final line = c.batters[id];
      return {
        'name': _name(id),
        'runs': line?.runs ?? 0,
        'balls': line?.balls ?? 0,
      };
    }

    final bowlerId = c.currentBowler;
    final bowler = bowlerId == null ? null : c.bowlers[bowlerId];
    return {
      'innings': c.index,
      'battingTeam': teamShortNames[c.battingTeamId] ?? '',
      'bowlingTeam': teamShortNames[c.bowlingTeamId] ?? '',
      'runs': c.runs,
      'wickets': c.wickets,
      'overs': oversText(c.legalBalls, _bpo),
      'maxOvers': state.config.overs,
      'target': state.target,
      'crr': state.currentRunRate.toStringAsFixed(2),
      'rrr': state.requiredRunRate?.toStringAsFixed(2),
      'striker': batter(c.striker),
      'nonStriker': batter(c.nonStriker),
      'bowler': bowler == null
          ? null
          : {
              'name': _name(bowlerId),
              'figures':
                  '${bowler.wickets}-${bowler.runs} (${oversText(bowler.legalBalls, _bpo)})',
            },
      'thisOver': c.thisOver,
      'status': statusText,
      'complete': state.isComplete,
    };
  }

  Map<String, dynamic> buildScorecard() => {
    'innings': [
      for (final inn in state.innings)
        {
          'team': teamNames[inn.battingTeamId] ?? '',
          'runs': inn.runs,
          'wickets': inn.wickets,
          'overs': oversText(inn.legalBalls, _bpo),
          'extras':
              '${inn.extras} (wd ${inn.wides}, nb ${inn.noBalls}, b ${inn.byes}, lb ${inn.legByes})',
          'batters': [
            for (final b in inn.batters.values)
              {
                'name': _name(b.playerId),
                'dismissal': b.isOut
                    ? _resolve(b.dismissal)
                    : b.retired
                    ? 'retired hurt'
                    : 'not out',
                'runs': b.runs,
                'balls': b.balls,
                'fours': b.fours,
                'sixes': b.sixes,
                'sr': b.strikeRate.toStringAsFixed(1),
              },
          ],
          'bowlers': [
            for (final b in inn.bowlers.values)
              {
                'name': _name(b.playerId),
                'overs': oversText(b.legalBalls, _bpo),
                'maidens': b.maidens,
                'runs': b.runs,
                'wickets': b.wickets,
                'economy': b.economy(_bpo).toStringAsFixed(2),
              },
          ],
          'fallOfWickets': [
            for (final f in inn.fallOfWickets)
              '${f.runs}-${f.wicketNumber} (${_name(f.playerId)}, ${f.overs})',
          ],
        },
    ],
    'result': resultText,
    'status': statusText,
  };

  List<InningsSummary> buildInningsSummaries() => [
    for (final inn in state.innings)
      InningsSummary(
        teamId: inn.battingTeamId,
        runs: inn.runs,
        wickets: inn.wickets,
        legalBalls: inn.legalBalls,
        allOut: inn.wickets >= state.config.maxWickets,
      ),
  ];

  /// Per-player figures for this match (for leaderboards and career stats).
  Map<String, Map<String, dynamic>> buildPlayerStats() {
    final out = <String, Map<String, dynamic>>{};
    Map<String, dynamic> row(String id, String teamId) => out.putIfAbsent(
      id,
      () => {
        'name': _name(id),
        'teamId': teamId,
        'batted': false,
        'out': false,
        'runs': 0,
        'balls': 0,
        'fours': 0,
        'sixes': 0,
        'ballsBowled': 0,
        'runsConceded': 0,
        'wickets': 0,
        'maidens': 0,
        'catches': 0,
        'stumpings': 0,
        'runOuts': 0,
      },
    );
    for (final MapEntry(key: teamId, value: ids) in squads.entries) {
      for (final id in ids) {
        row(id, teamId);
      }
    }
    for (final inn in state.innings) {
      for (final b in inn.batters.values) {
        row(b.playerId, inn.battingTeamId)
          ..['batted'] = true
          ..['out'] = b.isOut
          ..['runs'] = b.runs
          ..['balls'] = b.balls
          ..['fours'] = b.fours
          ..['sixes'] = b.sixes;
      }
      for (final b in inn.bowlers.values) {
        row(b.playerId, inn.bowlingTeamId)
          ..['ballsBowled'] = b.legalBalls
          ..['runsConceded'] = b.runs
          ..['wickets'] = b.wickets
          ..['maidens'] = b.maidens;
      }
      for (final (map, key) in [
        (inn.catches, 'catches'),
        (inn.stumpings, 'stumpings'),
        (inn.runOuts, 'runOuts'),
      ]) {
        for (final e in map.entries) {
          final r = row(e.key, inn.bowlingTeamId);
          r[key] = (r[key] as int) + e.value;
        }
      }
    }
    for (final r in out.values) {
      r['points'] = mvpPoints(r);
    }
    return out;
  }

  /// Player of the match, picked by MVP points (null before any ball).
  Map<String, dynamic>? buildAwards() {
    final stats = buildPlayerStats();
    final best = playerOfTheMatch(
      stats,
      winnerTeamId: state.result?.winnerTeamId,
    );
    if (best == null) return null;
    return {
      'playerOfMatch': {
        'id': best.key,
        'name': best.value['name'],
        'points': best.value['points'],
        'teamId': best.value['teamId'],
      },
    };
  }
}
