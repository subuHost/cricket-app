import 'awards.dart';
import 'commentary.dart';
import 'charts.dart';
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

  /// How many commentary lines go on the match document.
  static const recentCommentary = 6;

  /// A commentary line with names filled in, as stored in `live.recent`.
  Map<String, dynamic> commentaryMap(CommentaryLine line) => {
    'seq': line.seq,
    'over': line.over,
    'en': Commentary.resolve(line.en, names, teamNames),
    'hi': Commentary.resolve(line.hi, names, teamNames),
    if (line.isKey) 'key': true,
  };

  /// The newest commentary lines, newest first.
  List<Map<String, dynamic>> buildRecentCommentary() => [
    for (final line in state.commentary.reversed.take(recentCommentary))
      commentaryMap(line),
  ];

  String get resultText {
    final r = state.result;
    if (r == null) return '';
    if (r.superOvers > 0) {
      final which = r.superOvers == 1 ? 'super over' : 'super overs';
      if (r.isTie) return 'Match tied ($which tied)';
      return 'Match tied. ${teamNames[r.winnerTeamId]} won the $which';
    }
    final suffix = r.revised ? ' (revised target)' : '';
    if (r.isTie) return 'Match tied$suffix';
    return '${teamNames[r.winnerTeamId]} won by ${r.margin}$suffix';
  }

  /// "Super over" (or "Super over 2") for super-over innings, else empty.
  static String inningsLabel(int index) {
    final n = MatchConfig.superOverNumber(index);
    if (n == 0) return '';
    return n == 1 ? 'Super over' : 'Super over $n';
  }

  /// One-line status shown under the score, e.g. "Need 24 from 18 balls".
  String get statusText {
    if (state.isComplete) return resultText;
    final c = state.current;
    if (c == null) return '';
    final label = inningsLabel(c.index);
    final prefix = label.isEmpty ? '' : '$label: ';
    if (state.awaitingNextInnings) {
      final overs = state.config.oversFor(c.index + 1);
      final inOvers = state.config.isRevised && c.index == 0
          ? ' from $overs over${overs == 1 ? '' : 's'}'
          : '';
      return '$prefix${teamNames[c.bowlingTeamId]} need ${state.nextTarget} to win$inOvers';
    }
    if (c.index.isOdd) {
      final need = state.runsNeeded ?? 0;
      final balls = state.ballsRemaining ?? 0;
      return '${prefix}Need $need from $balls ball${balls == 1 ? '' : 's'}';
    }
    if (label.isNotEmpty) return label;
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
      'maxOvers': state.currentOvers,
      'target': state.target,
      if (MatchConfig.isSuperOver(c.index))
        'superOver': MatchConfig.superOverNumber(c.index),
      if (state.config.isRevised) 'revised': true,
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
      'partnership': {'runs': c.partnershipRuns, 'balls': c.partnershipBalls},
      'status': statusText,
      'complete': state.isComplete,
      'recent': buildRecentCommentary(),
    };
  }

  Map<String, dynamic> buildScorecard() => {
    'innings': [
      for (final inn in state.innings)
        {
          // Older app versions show only 'team', so the label goes in it.
          'team': [
            teamNames[inn.battingTeamId] ?? '',
            inningsLabel(inn.index),
          ].where((t) => t.isNotEmpty).join(' · '),
          if (MatchConfig.isSuperOver(inn.index))
            'superOver': MatchConfig.superOverNumber(inn.index),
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
          ..._chartMaps(inn.index),
        },
    ],
    'result': resultText,
    'status': statusText,
  };

  /// The two main innings for the points table. Super overs don't count
  /// towards net run rate. When the chase was revised, the side batting
  /// first is credited with (revised target - 1) runs from the chase's
  /// overs, as in the ICC playing conditions.
  late final Map<int, InningsCharts> _charts = {
    for (final c in InningsCharts.fromBalls(state.balls, _bpo)) c.index: c,
  };

  /// Partnerships and chart data for one scorecard innings. Kept compact
  /// (plain int lists, names instead of ids) because the match document is
  /// rewritten every ball. Firestore can't store a list inside a list, so
  /// the wagon wheel is a list of maps.
  Map<String, dynamic> _chartMaps(int index) {
    final c = _charts[index];
    if (c == null) return const {};
    return {
      'overRuns': c.overRuns,
      'overWickets': c.overWickets,
      'partnerships': [
        for (final p in c.partnerships)
          {
            'wicket': p.wicket,
            'runs': p.runs,
            'balls': p.balls,
            'a': _name(p.firstId),
            'aRuns': p.firstRuns,
            'aBalls': p.firstBalls,
            'b': p.secondId.isEmpty ? '' : _name(p.secondId),
            'bRuns': p.secondRuns,
            'bBalls': p.secondBalls,
            if (p.unbroken) 'unbroken': true,
          },
      ],
      if (c.zoneRuns.isNotEmpty)
        'wagon': [
          for (final MapEntry(key: id, value: zones) in c.zoneRuns.entries)
            {'name': _name(id), 'zones': zones},
        ],
    };
  }

  List<InningsSummary> buildInningsSummaries() {
    final config = state.config;
    return [
      for (final inn in state.innings.take(2))
        if (inn.index == 0 && config.isRevised && state.innings.length > 1)
          InningsSummary(
            teamId: inn.battingTeamId,
            runs: state.targetFor(1)! - 1,
            wickets: inn.wickets,
            legalBalls: config.quotaBalls(1),
            allOut: false,
            quotaBalls: config.quotaBalls(1),
          )
        else
          InningsSummary(
            teamId: inn.battingTeamId,
            runs: inn.runs,
            wickets: inn.wickets,
            legalBalls: inn.legalBalls,
            allOut: inn.wickets >= config.maxWickets,
            quotaBalls: config.quotaBalls(inn.index),
          ),
    ];
  }

  /// Per-player figures for this match (for leaderboards and career stats).
  /// Super overs are left out, as in official records.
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
    for (final inn in state.innings.take(2)) {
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
