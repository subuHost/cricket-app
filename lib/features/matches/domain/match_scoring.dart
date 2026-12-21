import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/domain/match.dart';

/// Connects a [CricketMatch] to the pure scoring engine.
class MatchScoring {
  /// Builds a [MatchState] for a match from its balls.
  static MatchState stateFor(
    CricketMatch m,
    List<Ball> balls, {
    bool? secondInningsStarted,
  }) => ScoringEngine.replay(
    m.config,
    balls,
    secondInningsStarted: secondInningsStarted ?? m.secondInningsStarted,
  );

  /// The state after [removed] is undone or deleted, leaving [remaining].
  ///
  /// If the scorer started the 2nd innings early and then removes a
  /// 1st-innings ball while the 2nd innings has no balls yet, the 1st
  /// innings is reopened so it can be finished properly.
  static MatchState afterRemoving(
    CricketMatch m,
    Ball removed,
    List<Ball> remaining,
  ) {
    final reopen =
        removed.innings == 0 && remaining.every((b) => b.innings == 0);
    return stateFor(m, remaining, secondInningsStarted: reopen ? false : null);
  }

  /// The live and scorecard maps saved on the match document.
  static MatchSnapshot snapshotFor(CricketMatch m, MatchState state) =>
      MatchSnapshot(
        state: state,
        names: m.playerNames,
        teamNames: {m.teamA.id: m.teamA.name, m.teamB.id: m.teamB.name},
        teamShortNames: {
          m.teamA.id: m.teamA.shortName,
          m.teamB.id: m.teamB.shortName,
        },
        squads: {m.teamA.id: m.xiA, m.teamB.id: m.xiB},
      );
}
