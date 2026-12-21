import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/domain/match.dart';

/// Connects a [CricketMatch] to the pure scoring engine.
class MatchScoring {
  /// Builds a [MatchState] for a match from its balls.
  static MatchState stateFor(
    CricketMatch m,
    List<Ball> balls, {
    int? inningsStarted,
  }) => ScoringEngine.replay(
    m.config,
    balls,
    inningsStarted: inningsStarted ?? m.inningsStarted,
  );

  /// The state after [removed] is undone or deleted, leaving [remaining].
  ///
  /// If the removed ball was the last one of its innings and the innings
  /// after it has no balls yet (2nd innings or a super over just started),
  /// that innings is reopened so it can be finished properly. Undoing the
  /// last ball of a tied match this way also removes an unstarted super over.
  static MatchState afterRemoving(
    CricketMatch m,
    Ball removed,
    List<Ball> remaining,
  ) {
    final reopen = remaining.every((b) => b.innings <= removed.innings);
    return stateFor(
      m,
      remaining,
      inningsStarted: reopen ? removed.innings + 1 : null,
    );
  }

  /// The scorer's suggested target when the chase is cut to [revisedOvers],
  /// using the score at this moment (see `RevisedTarget`).
  static int parTarget(CricketMatch m, MatchState state, int revisedOvers) {
    final chase = state.innings.length > 1 ? state.innings[1] : null;
    return RevisedTarget.calculate(
      firstInningsRuns: state.innings[0].runs,
      firstInningsOvers: m.overs,
      originalOvers: m.overs,
      revisedOvers: revisedOvers,
      maxWickets: m.config.maxWickets,
      ballsBowled: chase?.legalBalls ?? 0,
      wicketsLost: chase?.wickets ?? 0,
      ballsPerOver: m.ballsPerOver,
    );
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
