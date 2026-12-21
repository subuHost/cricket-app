import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

/// Builds balls with running seq numbers.
class _Balls {
  final list = <Ball>[];

  void add({
    int innings = 0,
    required String striker,
    required String nonStriker,
    String bowler = 'b1',
    int runs = 0,
    ExtraType extra = ExtraType.none,
    int extraRuns = 0,
    Wicket? wicket,
    int? zone,
    bool event = false,
  }) => list.add(
    Ball(
      seq: list.length + 1,
      innings: innings,
      strikerId: striker,
      nonStrikerId: nonStriker,
      bowlerId: bowler,
      batRuns: runs,
      extra: extra,
      extraRuns: extraRuns,
      wicket: wicket,
      shotZone: zone,
      isEvent: event,
    ),
  );
}

const _cfg = MatchConfig(
  teamAId: 'A',
  teamBId: 'B',
  battingFirstTeamId: 'A',
  overs: 2,
  ballsPerOver: 6,
  playersPerSide: 4,
);

void main() {
  group('ShotZones', () {
    test('zone numbers go clockwise from straight down the ground', () {
      // Up on screen and a little right: long off.
      expect(ShotZones.fromOffset(1, -10), 1);
      // Right (off side for a right hander, keeper view): point area.
      expect(ShotZones.fromOffset(10, -1), 2);
      expect(ShotZones.fromOffset(10, 1), 3);
      // Behind, keeper's right: third man.
      expect(ShotZones.fromOffset(1, 10), 4);
      expect(ShotZones.fromOffset(-1, 10), 5);
      expect(ShotZones.fromOffset(-10, 1), 6);
      expect(ShotZones.fromOffset(-10, -1), 7);
      expect(ShotZones.fromOffset(-1, -10), 8);
    });

    test('stored zones are checked', () {
      expect(ShotZones.parse(3), 3);
      expect(ShotZones.parse(0), isNull);
      expect(ShotZones.parse(9), isNull);
      expect(ShotZones.parse('4'), isNull);
      expect(ShotZones.name(4), 'Third man');
    });

    test('shot zone survives toMap, fromMap and copyWith', () {
      const ball = Ball(
        seq: 1,
        innings: 0,
        strikerId: 'a',
        nonStrikerId: 'b',
        bowlerId: 'c',
        batRuns: 4,
        shotZone: 2,
      );
      final back = Ball.fromMap(ball.toMap());
      expect(back.shotZone, 2);
      expect(back.copyWith(batRuns: 6).shotZone, 2);
      expect(back.copyWith(clearShotZone: true).shotZone, isNull);
      expect(
        const Ball(
          seq: 2,
          innings: 0,
          strikerId: 'a',
          nonStrikerId: 'b',
          bowlerId: 'c',
        ).toMap().containsKey('shotZone'),
        isFalse,
      );
    });
  });

  group('InningsCharts', () {
    test('runs and wickets per over, worm and extras', () {
      final b = _Balls();
      // Over 1: 1, wide, 4, dot, W, dot, 2 (6 legal balls).
      b.add(striker: 'a1', nonStriker: 'a2', runs: 1);
      b.add(striker: 'a2', nonStriker: 'a1', extra: ExtraType.wide);
      b.add(striker: 'a2', nonStriker: 'a1', runs: 4);
      b.add(striker: 'a2', nonStriker: 'a1');
      b.add(
        striker: 'a2',
        nonStriker: 'a1',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a2'),
      );
      b.add(striker: 'a3', nonStriker: 'a1');
      b.add(striker: 'a3', nonStriker: 'a1', runs: 2);
      // Over 2 (unfinished): 6.
      b.add(striker: 'a1', nonStriker: 'a3', bowler: 'b2', runs: 6);

      final charts = InningsCharts.fromBalls(b.list, 6).single;
      expect(charts.index, 0);
      expect(charts.overRuns, [8, 6]);
      expect(charts.overWickets, [1, 0]);
      expect(charts.worm, [8, 14]);
    });

    test('partnerships split at wickets and count each batter', () {
      final b = _Balls();
      b.add(striker: 'a1', nonStriker: 'a2', runs: 4);
      b.add(striker: 'a1', nonStriker: 'a2', runs: 1);
      b.add(
        striker: 'a2',
        nonStriker: 'a1',
        extra: ExtraType.legBye,
        extraRuns: 1,
      );
      b.add(striker: 'a1', nonStriker: 'a2', extra: ExtraType.wide);
      b.add(
        striker: 'a1',
        nonStriker: 'a2',
        wicket: const Wicket(
          kind: WicketKind.caught,
          playerOutId: 'a1',
          fielderId: 'b3',
        ),
      );
      b.add(striker: 'a3', nonStriker: 'a2', runs: 2);

      final p = InningsCharts.fromBalls(b.list, 6).single.partnerships;
      expect(p, hasLength(2));
      expect(p[0].wicket, 1);
      expect([p[0].firstId, p[0].secondId], ['a1', 'a2']);
      expect(p[0].runs, 7); // 4 + 1 + 1 leg bye + 1 wide
      expect(p[0].balls, 4); // the wide is not a legal ball
      expect(p[0].firstRuns, 5);
      expect(p[0].firstBalls, 3); // a wide is not faced
      expect(p[0].secondRuns, 0);
      expect(p[0].secondBalls, 1);
      expect(p[0].unbroken, isFalse);
      expect(p[1].wicket, 2);
      expect(p[1].firstId, 'a3');
      expect(p[1].runs, 2);
      expect(p[1].unbroken, isTrue);
    });

    test('run out of the non-striker ends the stand; retired hurt too', () {
      final b = _Balls();
      b.add(
        striker: 'a1',
        nonStriker: 'a2',
        runs: 1,
        wicket: const Wicket(kind: WicketKind.runOut, playerOutId: 'a2'),
      );
      b.add(striker: 'a3', nonStriker: 'a1', runs: 2);
      b.add(
        striker: 'a3',
        nonStriker: 'a1',
        event: true,
        wicket: const Wicket(kind: WicketKind.retiredHurt, playerOutId: 'a3'),
      );
      b.add(striker: 'a4', nonStriker: 'a1', runs: 3);

      final c = InningsCharts.fromBalls(b.list, 6).single;
      expect(c.partnerships.map((p) => p.wicket), [1, 2, 2]);
      expect(c.partnerships.map((p) => p.runs), [1, 2, 3]);
      // Retired hurt is not a wicket.
      expect(c.overWickets, [1]);
    });

    test('wagon wheel adds bat runs by zone per batter', () {
      final b = _Balls();
      b.add(striker: 'a1', nonStriker: 'a2', runs: 4, zone: 2);
      b.add(striker: 'a1', nonStriker: 'a2', runs: 6, zone: 8);
      b.add(striker: 'a1', nonStriker: 'a2', runs: 1, zone: 2);
      b.add(striker: 'a2', nonStriker: 'a1', runs: 2, zone: 5);
      // No zone picked, and a dot with a stale zone: both left out.
      b.add(striker: 'a2', nonStriker: 'a1', runs: 4);
      b.add(striker: 'a2', nonStriker: 'a1', zone: 3);

      final c = InningsCharts.fromBalls(b.list, 6).single;
      expect(c.zoneRuns['a1'], [0, 5, 0, 0, 0, 0, 0, 6]);
      expect(c.zoneRuns['a2'], [0, 0, 0, 0, 2, 0, 0, 0]);
      expect(c.teamZoneRuns, [0, 5, 0, 0, 2, 0, 0, 6]);
    });

    test('each innings, super overs included, gets its own charts', () {
      final b = _Balls();
      b.add(striker: 'a1', nonStriker: 'a2', runs: 1);
      b.add(innings: 1, striker: 'x1', nonStriker: 'x2', runs: 2);
      b.add(innings: 2, striker: 'x1', nonStriker: 'x2', runs: 3);
      final all = InningsCharts.fromBalls(b.list, 6);
      expect(all.map((c) => c.index), [0, 1, 2]);
      expect(all.map((c) => c.overRuns.single), [1, 2, 3]);
    });
  });

  group('snapshot', () {
    test('scorecard innings carry partnerships, overs and wagon wheel', () {
      final b = _Balls();
      b.add(striker: 'a1', nonStriker: 'a2', runs: 4, zone: 1);
      b.add(
        striker: 'a1',
        nonStriker: 'a2',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a1'),
      );
      b.add(striker: 'a3', nonStriker: 'a2', runs: 1);
      final state = ScoringEngine.replay(_cfg, b.list);
      final snap = MatchSnapshot(
        state: state,
        names: const {'a1': 'Ravi', 'a2': 'Sachin', 'a3': 'Amol'},
        teamNames: const {'A': 'Alpha', 'B': 'Beta'},
        teamShortNames: const {'A': 'ALP', 'B': 'BET'},
      );
      final inn =
          (snap.buildScorecard()['innings'] as List).first
              as Map<String, dynamic>;
      expect(inn['overRuns'], [5]);
      expect(inn['overWickets'], [1]);
      final parts = inn['partnerships'] as List;
      expect(parts, hasLength(2));
      expect(parts[0], {
        'wicket': 1,
        'runs': 4,
        'balls': 2,
        'a': 'Ravi',
        'aRuns': 4,
        'aBalls': 2,
        'b': 'Sachin',
        'bRuns': 0,
        'bBalls': 0,
      });
      expect(parts[1]['unbroken'], isTrue);
      expect(inn['wagon'], [
        {
          'name': 'Ravi',
          'zones': [4, 0, 0, 0, 0, 0, 0, 0],
        },
      ]);

      final live = snap.buildLive();
      expect(live['partnership'], {'runs': 1, 'balls': 1});
    });

    test('no wagon key when no zones were picked', () {
      final b = _Balls()..add(striker: 'a1', nonStriker: 'a2', runs: 4);
      final state = ScoringEngine.replay(_cfg, b.list);
      final inn =
          (MatchSnapshot(
                        state: state,
                        names: const {},
                        teamNames: const {},
                        teamShortNames: const {},
                      ).buildScorecard()['innings']
                      as List)
                  .first
              as Map<String, dynamic>;
      expect(inn.containsKey('wagon'), isFalse);
      expect(inn['overRuns'], [4]);
    });
  });
}
