import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

const config = MatchConfig(
  teamAId: 'A',
  teamBId: 'B',
  battingFirstTeamId: 'A',
  overs: 2,
  playersPerSide: 3, // Innings ends at 2 wickets.
);

/// Helper that records balls the way the scoring screen does: it keeps track
/// of who is on strike using the engine's own output.
class Recorder {
  Recorder({this.cfg = config});

  final MatchConfig cfg;
  final balls = <Ball>[];
  int innings = 0;
  String striker = 'a1';
  String nonStriker = 'a2';
  String bowler = 'b1';

  MatchState get state =>
      ScoringEngine.replay(cfg, balls, secondInningsStarted: innings == 1);

  void ball({
    int bat = 0,
    ExtraType extra = ExtraType.none,
    int extraRuns = 0,
    Wicket? wicket,
    String? newBatter,
    String? nextBowler,
  }) {
    balls.add(
      Ball(
        seq: balls.length + 1,
        innings: innings,
        strikerId: striker,
        nonStrikerId: nonStriker,
        bowlerId: bowler,
        batRuns: bat,
        extra: extra,
        extraRuns: extraRuns,
        wicket: wicket,
      ),
    );
    final inn = state.current!;
    striker = inn.striker ?? newBatter ?? striker;
    nonStriker = inn.nonStriker ?? newBatter ?? nonStriker;
    if (inn.needsNewBowler && nextBowler != null) bowler = nextBowler;
  }
}

void main() {
  group('scoring engine', () {
    test('runs, strike rotation and end of over', () {
      final r = Recorder();
      r.ball(bat: 1); // a1 -> a2 on strike
      expect(r.state.current!.striker, 'a2');
      r.ball(bat: 4);
      r.ball(bat: 0);
      r.ball(bat: 2);
      r.ball(bat: 0);
      r.ball(
        bat: 1,
        nextBowler: 'b2',
      ); // odd run then over ends: a2 keeps strike
      final inn = r.state.current!;
      expect(inn.runs, 8);
      expect(inn.legalBalls, 6);
      expect(inn.striker, 'a2');
      expect(inn.needsNewBowler, isTrue);
      expect(inn.previousOverBowler, 'b1');
      expect(inn.batters['a2']!.runs, 7);
      expect(inn.batters['a2']!.balls, 5);
      expect(inn.batters['a2']!.fours, 1);
      expect(inn.bowlers['b1']!.runs, 8);
      expect(oversText(inn.legalBalls, 6), '1.0');
    });

    test('wides and no-balls are not legal balls', () {
      final r = Recorder();
      r.ball(extra: ExtraType.wide);
      r.ball(extra: ExtraType.wide, extraRuns: 4);
      r.ball(extra: ExtraType.noBall, bat: 6);
      final inn = r.state.current!;
      expect(inn.legalBalls, 0);
      expect(inn.runs, 1 + 5 + 7);
      expect(inn.wides, 6);
      expect(inn.noBalls, 1);
      expect(inn.batters['a1']!.runs, 6);
      expect(inn.batters['a1']!.balls, 1); // No-ball counts as faced, wide not.
      expect(inn.bowlers['b1']!.runs, 13);
      expect(inn.bowlers['b1']!.legalBalls, 0);
    });

    test('byes go to the team, not the batter or bowler', () {
      final r = Recorder();
      r.ball(extra: ExtraType.legBye, extraRuns: 1);
      final inn = r.state.current!;
      expect(inn.runs, 1);
      expect(inn.legByes, 1);
      expect(inn.batters['a1']!.runs, 0);
      expect(inn.batters['a1']!.balls, 1);
      expect(inn.bowlers['b1']!.runs, 0);
      expect(inn.striker, 'a2');
    });

    test('maiden over', () {
      final r = Recorder();
      for (var i = 0; i < 6; i++) {
        r.ball(nextBowler: 'b2');
      }
      expect(r.state.current!.bowlers['b1']!.maidens, 1);
    });

    test('wicket leaves an empty slot and credits the bowler', () {
      final r = Recorder();
      r.ball(
        wicket: const Wicket(
          kind: WicketKind.caught,
          playerOutId: 'a1',
          fielderId: 'b3',
        ),
      );
      final inn = r.state.current!;
      expect(inn.wickets, 1);
      expect(inn.striker, isNull);
      expect(inn.nonStriker, 'a2');
      expect(inn.bowlers['b1']!.wickets, 1);
      expect(inn.batters['a1']!.isOut, isTrue);
      expect(inn.fallOfWickets.single.runs, 0);
    });

    test('run out does not credit the bowler', () {
      final r = Recorder();
      r.ball(
        bat: 1,
        wicket: const Wicket(kind: WicketKind.runOut, playerOutId: 'a2'),
      );
      final inn = r.state.current!;
      expect(inn.runs, 1);
      expect(inn.bowlers['b1']!.wickets, 0);
      // They crossed for one; a2 was run out at the striker's end, so the
      // new batter faces and a1 is at the non-striker's end.
      expect(inn.striker, isNull);
      expect(inn.nonStriker, 'a1');
    });

    test('innings ends when all out, chase result by wickets', () {
      final r = Recorder();
      r.ball(bat: 4);
      r.ball(
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a1'),
        newBatter: 'a3',
      );
      r.ball(
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a3'),
      );
      var s = r.state;
      expect(s.innings[0].isComplete, isTrue);
      expect(s.awaitingSecondInnings, isTrue);

      r
        ..innings = 1
        ..striker = 'b1'
        ..nonStriker = 'b2'
        ..bowler = 'a1';
      s = r.state;
      expect(s.target, 5);
      r.ball(bat: 6);
      s = r.state;
      expect(s.isComplete, isTrue);
      expect(s.result!.winnerTeamId, 'B');
      expect(s.result!.margin, '2 wickets');
    });

    test('first team wins by runs when overs run out', () {
      final r = Recorder(
        cfg: const MatchConfig(
          teamAId: 'A',
          teamBId: 'B',
          battingFirstTeamId: 'A',
          overs: 1,
          playersPerSide: 3,
        ),
      );
      for (var i = 0; i < 6; i++) {
        r.ball(bat: 2);
      }
      expect(r.state.innings[0].runs, 12);
      r
        ..innings = 1
        ..striker = 'b1'
        ..nonStriker = 'b2'
        ..bowler = 'a1';
      for (var i = 0; i < 6; i++) {
        r.ball(bat: 1);
      }
      final s = r.state;
      expect(s.result!.winnerTeamId, 'A');
      expect(s.result!.margin, '6 runs');
    });

    test('ball labels', () {
      Ball b({
        int bat = 0,
        ExtraType e = ExtraType.none,
        int x = 0,
        Wicket? w,
      }) => Ball(
        seq: 1,
        innings: 0,
        strikerId: 's',
        nonStrikerId: 'n',
        bowlerId: 'b',
        batRuns: bat,
        extra: e,
        extraRuns: x,
        wicket: w,
      );
      expect(b().label, '•');
      expect(b(bat: 4).label, '4');
      expect(b(e: ExtraType.wide).label, 'Wd');
      expect(b(e: ExtraType.wide, x: 2).label, '3Wd');
      expect(b(e: ExtraType.noBall, bat: 4).label, '4Nb');
      expect(b(e: ExtraType.legBye, x: 1).label, '1Lb');
      expect(
        b(
          w: const Wicket(kind: WicketKind.bowled, playerOutId: 's'),
        ).label,
        'W',
      );
    });
  });

  group('points table', () {
    test('points and net run rate', () {
      final rows = PointsTable.build(
        ['A', 'B', 'C'],
        const [
          CompletedMatch(
            teamAId: 'A',
            teamBId: 'B',
            maxLegalBalls: 120,
            winnerTeamId: 'A',
            innings: [
              InningsSummary(
                teamId: 'A',
                runs: 150,
                wickets: 5,
                legalBalls: 120,
                allOut: false,
              ),
              InningsSummary(
                teamId: 'B',
                runs: 100,
                wickets: 10,
                legalBalls: 90,
                allOut: true,
              ),
            ],
          ),
        ],
      );
      expect(rows.first.teamId, 'A');
      expect(rows.first.points, 2);
      // A: 150/20 - 100/20 (all out counts as 20 overs) = 2.5
      expect(rows.first.netRunRate, closeTo(2.5, 0.0001));
      expect(rows[1].teamId, 'C'); // 0 points, NRR 0 beats B's -2.5
      expect(rows.last.teamId, 'B');
      expect(rows.last.netRunRate, closeTo(-2.5, 0.0001));
    });
  });

  group('fixtures', () {
    test('round robin covers every pair once', () {
      final f = roundRobin(['A', 'B', 'C', 'D', 'E']);
      expect(f.length, 10);
      final pairs = f
          .map((x) => ([x.teamAId, x.teamBId]..sort()).join())
          .toSet();
      expect(pairs.length, 10);
      // No team plays twice in a round.
      for (var round = 1; round <= 5; round++) {
        final teams = f
            .where((x) => x.round == round)
            .expand((x) => [x.teamAId, x.teamBId])
            .toList();
        expect(teams.toSet().length, teams.length);
      }
    });
  });

  group('ball time', () {
    const base = Ball(
      seq: 3,
      innings: 0,
      strikerId: 's',
      nonStrikerId: 'n',
      bowlerId: 'b',
      batRuns: 4,
    );

    test('reads the saved time and keeps it when the ball is fixed', () {
      final at = DateTime.utc(2026, 12, 21, 10, 5);
      final ball = Ball.fromMap({...base.toMap(), 'at': at});
      expect(ball.at, at);
      expect(ball.copyWith(batRuns: 6).at, at);
      expect(
        Ball.fromMap({...base.toMap(), 'at': at.millisecondsSinceEpoch}).at,
        at,
      );
    });

    test('is not written by toMap and is optional', () {
      expect(base.toMap().containsKey('at'), isFalse);
      expect(Ball.fromMap(base.toMap()).at, isNull);
      expect(Ball.fromMap({...base.toMap(), 'at': 'soon'}).at, isNull);
    });
  });
}
