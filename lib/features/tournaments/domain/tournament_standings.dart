import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/domain/match.dart';

/// Points table and top players worked out from a tournament's matches.
/// Pure Dart, used by the PDF export (and can be used by the screens).
class TournamentStandings {
  TournamentStandings._(this.table, this.teamNames, this.players);

  factory TournamentStandings.of(
    Iterable<String> teamIds,
    List<CricketMatch> matches,
  ) {
    final names = <String, String>{};
    for (final m in matches) {
      names[m.teamA.id] = m.teamA.name;
      names[m.teamB.id] = m.teamB.name;
    }
    final table = PointsTable.build(teamIds, [
      for (final m in matches)
        if (m.status == MatchStatus.completed && m.inningsSummaries.isNotEmpty)
          CompletedMatch(
            teamAId: m.teamA.id,
            teamBId: m.teamB.id,
            maxLegalBalls: m.overs * m.ballsPerOver,
            innings: m.inningsSummaries,
            winnerTeamId: m.winnerTeamId,
            isTie: m.isTie,
          )
        else if (m.status == MatchStatus.abandoned)
          CompletedMatch(
            teamAId: m.teamA.id,
            teamBId: m.teamB.id,
            maxLegalBalls: m.overs * m.ballsPerOver,
            innings: const [],
            noResult: true,
          ),
    ]);

    final players = <String, PlayerTotals>{};
    for (final m in matches.where((m) => m.status == MatchStatus.completed)) {
      for (final e in m.playerMatchStats.entries) {
        final p = Map<String, dynamic>.from(e.value as Map);
        final t = players.putIfAbsent(
          e.key,
          () => PlayerTotals('${p['name'] ?? ''}'),
        );
        int n(String k) => (p[k] as num?)?.toInt() ?? 0;
        t.points += n('points');
        t.runs += n('runs');
        t.balls += n('balls');
        t.wickets += n('wickets');
        t.runsConceded += n('runsConceded');
      }
      final potm = m.awards['playerOfMatch'] as Map?;
      players[potm?['id']]?.playerOfMatch++;
    }
    return TournamentStandings._(table, names, players.values.toList());
  }

  final List<PointsRow> table;
  final Map<String, String> teamNames;
  final List<PlayerTotals> players;

  String teamName(String id) => teamNames[id] ?? id;

  List<PlayerTotals> get byPoints =>
      players.where((p) => p.points > 0).toList()
        ..sort((a, b) => b.points.compareTo(a.points));

  List<PlayerTotals> get byRuns =>
      players.where((p) => p.runs > 0).toList()
        ..sort((a, b) => b.runs.compareTo(a.runs));

  /// Most wickets; fewer runs conceded breaks a tie.
  List<PlayerTotals> get byWickets =>
      players.where((p) => p.wickets > 0).toList()..sort((a, b) {
        final w = b.wickets.compareTo(a.wickets);
        return w != 0 ? w : a.runsConceded.compareTo(b.runsConceded);
      });
}

class PlayerTotals {
  PlayerTotals(this.name);

  final String name;
  int points = 0;
  int runs = 0;
  int balls = 0;
  int wickets = 0;
  int runsConceded = 0;
  int playerOfMatch = 0;
}

/// NRR as shown in tables: always a sign and three decimals.
String formatNrr(double nrr) =>
    '${nrr >= 0 ? '+' : ''}${nrr.toStringAsFixed(3)}';
