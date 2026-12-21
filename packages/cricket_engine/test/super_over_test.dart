import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

const cfg = MatchConfig(
  teamAId: 'A',
  teamBId: 'B',
  battingFirstTeamId: 'A',
  overs: 1,
  playersPerSide: 4, // Main innings end at 3 wickets, super overs at 2.
);

/// Builds balls innings by innings. Batters and bowlers are named after the
/// batting side ('A' bats with 'A1', 'A2' and B bowls with 'B1').
class Match {
  Match([this.config = cfg]);

  final MatchConfig config;
  final balls = <Ball>[];

  /// Innings the scorer has opened (as stored on the match document).
  int started = 1;

  void innings(int index, String batting, List<int> runs, {int wickets = 0}) {
    final bowling = batting == 'A' ? 'B' : 'A';
    if (started < index + 1) started = index + 1;
    var w = 0;
    for (final r in runs) {
      balls.add(
        Ball(
          seq: balls.length + 1,
          innings: index,
          strikerId: '${batting}1',
          nonStrikerId: '${batting}2',
          bowlerId: '${bowling}1',
          batRuns: r,
        ),
      );
    }
    while (w < wickets) {
      w++;
      balls.add(
        Ball(
          seq: balls.length + 1,
          innings: index,
          strikerId: '$batting${w + 2}',
          nonStrikerId: '${batting}2',
          bowlerId: '${bowling}1',
          wicket: Wicket(
            kind: WicketKind.bowled,
            playerOutId: '$batting${w + 2}',
          ),
        ),
      );
    }
  }

  MatchState get state =>
      ScoringEngine.replay(config, balls, inningsStarted: started);

  MatchSnapshot get snapshot => MatchSnapshot(
    state: state,
    names: const {},
    teamNames: const {'A': 'Alpha', 'B': 'Bravo'},
    teamShortNames: const {'A': 'ALP', 'B': 'BRA'},
  );
}

/// A main match tied on 6 runs each.
Match tiedMatch() => Match()
  ..innings(0, 'A', [1, 1, 1, 1, 1, 1])
  ..innings(1, 'B', [1, 1, 1, 1, 1, 1]);

void main() {
  group('super over', () {
    test('a tied match can go to a super over', () {
      final m = tiedMatch();
      final s = m.state;
      expect(s.result!.isTie, isTrue);
      expect(s.result!.superOvers, 0);
      expect(s.canStartSuperOver, isTrue);
      expect(m.snapshot.resultText, 'Match tied');
    });

    test('no super over is opened unless the match is tied', () {
      final m = Match()
        ..innings(0, 'A', [4, 1, 1, 1, 1, 1])
        ..innings(1, 'B', [1, 1, 1, 1, 1, 1])
        ..started = 3;
      final s = m.state;
      expect(s.innings.length, 2);
      expect(s.result!.winnerTeamId, 'A');
      expect(s.canStartSuperOver, isFalse);
    });

    test('the side that batted second bats first in the super over', () {
      final m = tiedMatch()..started = 3;
      final s = m.state;
      expect(s.isComplete, isFalse);
      expect(s.innings.length, 3);
      expect(s.current!.battingTeamId, 'B');
      expect(s.current!.bowlingTeamId, 'A');
      expect(s.currentOvers, 1);
      expect(s.ballsRemaining, 6);
      expect(s.superOvers, 1);
      expect(m.snapshot.statusText, 'Super over');
      expect(m.snapshot.buildLive()['superOver'], 1);
      expect(m.snapshot.buildLive()['maxOvers'], 1);
    });

    test('super over ends after one over or two wickets', () {
      final m = tiedMatch()..innings(2, 'B', [4], wickets: 2);
      final s = m.state;
      expect(s.innings[2].isComplete, isTrue);
      expect(s.innings[2].wickets, 2);
      expect(s.awaitingNextInnings, isTrue);
      expect(s.nextTarget, 5);
      expect(m.snapshot.statusText, 'Super over: Alpha need 5 to win');
    });

    test('winning the super over wins the match', () {
      final m = tiedMatch()
        ..innings(2, 'B', [4, 1, 0, 0, 0, 0])
        ..innings(3, 'A', [6]);
      final s = m.state;
      expect(s.innings[3].battingTeamId, 'A');
      expect(s.innings[3].isComplete, isTrue, reason: 'target of 6 reached');
      expect(s.result!.winnerTeamId, 'A');
      expect(s.result!.isTie, isFalse);
      expect(s.result!.superOvers, 1);
      expect(m.snapshot.resultText, 'Match tied. Alpha won the super over');
    });

    test('defending the super over target wins too', () {
      final m = tiedMatch()
        ..innings(2, 'B', [4, 1, 0, 0, 0, 0])
        ..innings(3, 'A', [1, 1, 1, 0, 0, 0]);
      expect(m.state.result!.winnerTeamId, 'B');
    });

    test('a tied super over can be followed by another', () {
      final m = tiedMatch()
        ..innings(2, 'B', [4, 0, 0, 0, 0, 0])
        ..innings(3, 'A', [2, 2, 0, 0, 0, 0]);
      var s = m.state;
      expect(s.result!.isTie, isTrue);
      expect(s.result!.superOvers, 1);
      expect(s.canStartSuperOver, isTrue);
      expect(m.snapshot.resultText, 'Match tied (super over tied)');

      // The side that batted second in the last super over (A) goes first.
      m.started = 5;
      s = m.state;
      expect(s.innings.length, 5);
      expect(s.current!.battingTeamId, 'A');
      expect(MatchSnapshot.inningsLabel(4), 'Super over 2');

      m
        ..innings(4, 'A', [1, 0, 0, 0, 0, 0])
        ..innings(5, 'B', [2]);
      s = m.state;
      expect(s.result!.winnerTeamId, 'B');
      expect(s.result!.superOvers, 2);
      expect(m.snapshot.resultText, 'Match tied. Bravo won the super overs');
    });

    test('super overs stay out of stats, NRR and the scorecard totals', () {
      final m = tiedMatch()
        ..innings(2, 'B', [6, 6, 0, 0, 0, 0])
        ..innings(3, 'A', [1, 1, 1, 1, 1, 1]);
      final snap = m.snapshot;
      final stats = snap.buildPlayerStats();
      expect(stats['B1']!['runs'], 6, reason: 'main innings only');
      final summaries = snap.buildInningsSummaries();
      expect(summaries.length, 2);
      expect(summaries.map((e) => e.runs), [6, 6]);
      final card = snap.buildScorecard();
      expect((card['innings'] as List).length, 4);
      expect((card['innings'] as List)[2]['team'], 'Bravo · Super over');
      expect((card['innings'] as List)[2]['superOver'], 1);
    });

    test('undoing back into the main match removes the super over', () {
      final m = tiedMatch()..started = 3;
      m.balls.removeLast();
      final s = ScoringEngine.replay(cfg, m.balls, inningsStarted: 2);
      expect(s.innings.length, 2);
      expect(s.isComplete, isFalse);
    });
  });

  group('revised target', () {
    const base = MatchConfig(
      teamAId: 'A',
      teamBId: 'B',
      battingFirstTeamId: 'A',
      overs: 2,
      playersPerSide: 4,
    );
    MatchConfig revised({int? overs, int? target}) => MatchConfig(
      teamAId: 'A',
      teamBId: 'B',
      battingFirstTeamId: 'A',
      overs: 2,
      playersPerSide: 4,
      revisedOvers: overs,
      revisedTarget: target,
    );

    // A make 24 in 2 overs.
    Match first(MatchConfig c) => Match(c)..innings(0, 'A', List.filled(12, 2));

    test('the chase uses the revised overs and target', () {
      final m = first(revised(overs: 1, target: 15))..started = 2;
      final s = m.state;
      expect(s.target, 15);
      expect(s.currentOvers, 1);
      expect(s.ballsRemaining, 6);
      expect(m.snapshot.statusText, 'Need 15 from 6 balls');
      expect(m.snapshot.buildLive()['revised'], isTrue);
    });

    test('the innings break shows the revised target and overs', () {
      final m = first(revised(overs: 1, target: 15));
      expect(m.state.nextTarget, 15);
      expect(m.snapshot.statusText, 'Bravo need 15 to win from 1 over');
    });

    test('reaching the revised target wins', () {
      final m = first(revised(overs: 1, target: 15))
        ..innings(1, 'B', [6, 6, 4]);
      final s = m.state;
      expect(s.innings[1].isComplete, isTrue);
      expect(s.result!.winnerTeamId, 'B');
      expect(s.result!.revised, isTrue);
      expect(m.snapshot.resultText, 'Bravo won by 3 wickets (revised target)');
    });

    test('falling short loses by runs from the revised target', () {
      final m = first(revised(overs: 1, target: 15))
        ..innings(1, 'B', [1, 1, 1, 1, 1, 1]);
      final s = m.state;
      expect(s.innings[1].isComplete, isTrue, reason: 'revised over done');
      expect(s.result!.winnerTeamId, 'A');
      expect(s.result!.margin, '8 runs');
    });

    test('target minus one is a tie', () {
      final m = first(revised(overs: 1, target: 15))
        ..innings(1, 'B', [4, 4, 4, 1, 1, 0]);
      expect(m.state.result!.isTie, isTrue);
      expect(m.state.canStartSuperOver, isTrue);
    });

    test('a revised target without fewer overs still applies', () {
      final m = first(revised(target: 20))..innings(1, 'B', [6, 6, 6, 2]);
      expect(m.state.result!.winnerTeamId, 'B');
    });

    test('NRR credits the side batting first with target - 1 in the '
        'revised overs', () {
      final m = first(revised(overs: 1, target: 15))
        ..innings(1, 'B', [1, 1, 1, 1, 1, 1]);
      final summaries = m.snapshot.buildInningsSummaries();
      expect(summaries[0].runs, 14);
      expect(summaries[0].legalBalls, 6);
      expect(summaries[0].quotaBalls, 6);
      expect(summaries[1].runs, 6);
      expect(summaries[1].quotaBalls, 6);
    });

    test('unrevised matches are unchanged', () {
      final m = Match(base)
        ..innings(0, 'A', List.filled(12, 1))
        ..innings(1, 'B', [6, 6, 1]);
      expect(m.state.result!.winnerTeamId, 'B');
      expect(m.snapshot.resultText, 'Bravo won by 3 wickets');
    });
  });

  group('points table with quotas', () {
    test('an all-out side in a revised chase is charged the revised overs', () {
      final rows = PointsTable.build(
        ['A', 'B'],
        [
          const CompletedMatch(
            teamAId: 'A',
            teamBId: 'B',
            maxLegalBalls: 120,
            winnerTeamId: 'A',
            innings: [
              InningsSummary(
                teamId: 'A',
                runs: 119,
                wickets: 3,
                legalBalls: 60,
                allOut: false,
                quotaBalls: 60,
              ),
              InningsSummary(
                teamId: 'B',
                runs: 60,
                wickets: 10,
                legalBalls: 30,
                allOut: true,
                quotaBalls: 60,
              ),
            ],
          ),
        ],
      );
      final b = rows.firstWhere((r) => r.teamId == 'B');
      expect(b.ballsFaced, 60);
      expect(b.netRunRate, closeTo(6 - 11.9, 0.001));
    });

    test('old summaries without a quota use the match overs', () {
      final s = InningsSummary.fromMap({
        'teamId': 'A',
        'runs': 50,
        'wickets': 10,
        'legalBalls': 40,
        'allOut': true,
      });
      expect(s.quotaBalls, isNull);
      expect(s.toMap().containsKey('quotaBalls'), isFalse);
    });
  });

  group('revised target calculator', () {
    test('full overs keep the target at first innings + 1', () {
      expect(
        RevisedTarget.calculate(
          firstInningsRuns: 150,
          firstInningsOvers: 20,
          originalOvers: 20,
          revisedOvers: 20,
          maxWickets: 10,
        ),
        151,
      );
    });

    test('fewer overs give a target above the plain run-rate share', () {
      final t = RevisedTarget.calculate(
        firstInningsRuns: 150,
        firstInningsOvers: 20,
        originalOvers: 20,
        revisedOvers: 10,
        maxWickets: 10,
      );
      // Run-rate share would be 75 + 1; shorter games score faster.
      expect(t, greaterThan(76));
      expect(t, lessThan(151));
    });

    test('a cut after wickets have fallen costs the chase less', () {
      int at(int wickets) => RevisedTarget.calculate(
        firstInningsRuns: 150,
        firstInningsOvers: 20,
        originalOvers: 20,
        revisedOvers: 15,
        maxWickets: 10,
        ballsBowled: 60,
        wicketsLost: wickets,
      );
      expect(at(0), lessThan(at(6)));
      expect(at(6), lessThanOrEqualTo(151));
    });

    test('small sides use the same curve', () {
      expect(RevisedTarget.strength(0, 5), 1.0);
      expect(RevisedTarget.strength(5, 5), 0.0);
      expect(RevisedTarget.strength(1, 5), RevisedTarget.strength(2, 10));
    });
  });
}
