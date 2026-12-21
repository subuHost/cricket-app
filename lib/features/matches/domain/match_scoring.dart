import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/domain/match.dart';

/// Connects a [CricketMatch] to the pure scoring engine.
class MatchScoring {
  /// Builds a [MatchState] for a match from its balls.
  static MatchState stateFor(CricketMatch m, List<Ball> balls) =>
      ScoringEngine.replay(
        m.config,
        balls,
        secondInningsStarted: m.secondInningsStarted,
      );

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
      );
}
