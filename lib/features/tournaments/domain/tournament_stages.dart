import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/domain/match.dart';
import 'package:cricket_app/features/tournaments/domain/tournament.dart';

/// Connects a tournament and its matches to the engine's points tables and
/// knockout bracket. No Flutter, no Firestore: screens and the repository
/// both use it.
class TournamentStages {
  TournamentStages(this.tournament, List<CricketMatch> matches)
    : groupMatches = [
        for (final m in matches)
          if (!m.isKnockout) m,
      ],
      knockoutMatches = [
        for (final m in matches)
          if (m.isKnockout && m.koRound != null && m.koSlot != null) m,
      ];

  final Tournament tournament;
  final List<CricketMatch> groupMatches;
  final List<CricketMatch> knockoutMatches;

  static bool isFinished(CricketMatch m) =>
      m.status == MatchStatus.completed || m.status == MatchStatus.abandoned;

  /// A finished match as the points table sees it, or null if not finished.
  static CompletedMatch? completed(CricketMatch m) {
    if (m.status == MatchStatus.completed && m.inningsSummaries.isNotEmpty) {
      return CompletedMatch(
        teamAId: m.teamA.id,
        teamBId: m.teamB.id,
        maxLegalBalls: m.overs * m.ballsPerOver,
        innings: m.inningsSummaries,
        winnerTeamId: m.winnerTeamId,
        isTie: m.isTie,
      );
    }
    if (m.status == MatchStatus.abandoned) {
      return CompletedMatch(
        teamAId: m.teamA.id,
        teamBId: m.teamB.id,
        maxLegalBalls: m.overs * m.ballsPerOver,
        innings: const [],
        noResult: true,
      );
    }
    return null;
  }

  /// Each group (or the single league) with its sorted points table.
  List<(Group, List<PointsRow>)> standings() {
    final groups = tournament.groupsOrLeague;
    final single = groups.length == 1;
    return [
      for (final g in groups)
        (
          g,
          PointsTable.build(g.teamIds, [
            for (final m in groupMatches)
              if (single || m.group == g.name) ?completed(m),
          ]),
        ),
    ];
  }

  /// Group matches not finished yet.
  int get unfinishedGroupMatches =>
      groupMatches.where((m) => !isFinished(m)).length;

  /// Knockout teams, best seed first, from the current tables.
  List<String> seedsFromTables(int perGroup) =>
      knockoutSeeds([for (final (_, rows) in standings()) rows], perGroup);

  /// The match already created for a knockout tie, if any.
  CricketMatch? matchFor(int round, int slot) {
    for (final m in knockoutMatches) {
      if (m.koRound == round && m.koSlot == slot) return m;
    }
    return null;
  }

  /// The bracket so far, from the saved seeds and finished knockout matches.
  List<List<KnockoutTie>> bracket() {
    final results = <String, KnockoutOutcome>{
      for (final m in knockoutMatches)
        if (isFinished(m))
          Knockout.key(m.koRound!, m.koSlot!): KnockoutOutcome(
            winnerTeamId: m.status == MatchStatus.completed
                ? m.winnerTeamId
                : null,
          ),
    };
    return Knockout.bracket(tournament.knockoutSeeds, results);
  }

  /// Ties whose two teams are known but whose match is not created yet.
  List<KnockoutTie> tiesToCreate() => [
    for (final round in bracket())
      for (final tie in round)
        if (tie.ready && matchFor(tie.round, tie.slot) == null) tie,
  ];

  /// The tournament winner, once the final is decided.
  String? get champion => Knockout.champion(bracket());
}
