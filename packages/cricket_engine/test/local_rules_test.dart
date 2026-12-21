import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

const cfg = MatchConfig(
  teamAId: 'A',
  teamBId: 'B',
  battingFirstTeamId: 'A',
  overs: 2,
  playersPerSide: 3,
);

Ball b(
  int seq, {
  String s = 'a1',
  String n = 'a2',
  String bowler = 'b1',
  int bat = 0,
  ExtraType extra = ExtraType.none,
  int extraRuns = 0,
  Wicket? wicket,
  int? penalty,
  bool countsAsBall = false,
  bool event = false,
}) => Ball(
  seq: seq,
  innings: 0,
  strikerId: s,
  nonStrikerId: n,
  bowlerId: bowler,
  batRuns: bat,
  extra: extra,
  extraRuns: extraRuns,
  wicket: wicket,
  penalty: penalty,
  countsAsBall: countsAsBall,
  isEvent: event,
);

void main() {
  test('retired hurt is not a wicket and the batter can return', () {
    final balls = [
      b(1, bat: 4),
      b(
        2,
        event: true,
        wicket: const Wicket(kind: WicketKind.retiredHurt, playerOutId: 'a1'),
      ),
    ];
    var inn = ScoringEngine.replay(cfg, balls).current!;
    expect(inn.wickets, 0);
    expect(inn.legalBalls, 1);
    expect(inn.striker, isNull);
    expect(inn.batters['a1']!.retired, isTrue);
    expect(inn.thisOver, ['4']);

    // a3 comes in, then a1 returns after a3 is out.
    balls.add(
      b(
        3,
        s: 'a3',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a3'),
      ),
    );
    balls.add(b(4, s: 'a1', bat: 1));
    inn = ScoringEngine.replay(cfg, balls).current!;
    expect(inn.wickets, 1);
    expect(inn.batters['a1']!.retired, isFalse);
    expect(inn.batters['a1']!.runs, 5);
  });

  test('retired out counts as a wicket but not for the bowler', () {
    final inn = ScoringEngine.replay(cfg, [
      b(
        1,
        event: true,
        wicket: const Wicket(kind: WicketKind.retiredOut, playerOutId: 'a2'),
      ),
    ]).current!;
    expect(inn.wickets, 1);
    expect(inn.bowlers['b1'], isNull);
    expect(inn.nonStriker, isNull);
  });

  test('custom wide and no-ball runs, and wides that count as a ball', () {
    final inn = ScoringEngine.replay(cfg, [
      b(1, extra: ExtraType.wide, penalty: 2),
      b(2, extra: ExtraType.noBall, penalty: 0, bat: 2),
      b(3, extra: ExtraType.wide, penalty: 1, countsAsBall: true),
    ]).current!;
    expect(inn.runs, 2 + 2 + 1);
    expect(inn.wides, 3);
    expect(inn.noBalls, 0);
    expect(inn.legalBalls, 1);
    expect(inn.bowlers['b1']!.runs, 5);
    expect(inn.thisOver, ['2Wd', '2Nb', 'Wd']);
  });

  test('last man standing bats alone until all are out', () {
    const lms = MatchConfig(
      teamAId: 'A',
      teamBId: 'B',
      battingFirstTeamId: 'A',
      overs: 2,
      playersPerSide: 3,
      lastManStanding: true,
    );
    final balls = [
      b(
        1,
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a1'),
      ),
      b(
        2,
        s: 'a3',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a3'),
      ),
    ];
    var inn = ScoringEngine.replay(lms, balls).current!;
    expect(inn.isComplete, isFalse);
    expect(inn.solo, isTrue);
    expect(inn.striker, 'a2');
    expect(inn.nonStriker, isNull);

    // A single keeps the last batter on strike.
    balls.add(b(3, s: 'a2', n: '', bat: 1));
    inn = ScoringEngine.replay(lms, balls).current!;
    expect(inn.striker, 'a2');
    expect(inn.runs, 1);

    balls.add(
      b(
        4,
        s: 'a2',
        n: '',
        wicket: const Wicket(
          kind: WicketKind.caught,
          playerOutId: 'a2',
          fielderId: 'b2',
        ),
      ),
    );
    inn = ScoringEngine.replay(lms, balls).current!;
    expect(inn.isComplete, isTrue);
    expect(inn.wickets, 3);
    expect(inn.catches['b2'], 1);
  });

  test('editing a past ball re-scores the innings', () {
    final balls = [b(1, bat: 1), b(2, s: 'a2', n: 'a1', bat: 4)];
    final edited = [balls[0].copyWith(batRuns: 2), balls[1]];
    final inn = ScoringEngine.replay(cfg, edited).current!;
    expect(inn.runs, 6);
    expect(inn.batters['a1']!.runs, 2);
  });

  test('MVP points and player of the match', () {
    expect(mvpPoints({'runs': 52, 'fours': 5, 'sixes': 2}), 52 + 5 + 4 + 8);
    expect(
      mvpPoints({
        'wickets': 3,
        'maidens': 1,
        'ballsBowled': 24,
        'runsConceded': 18,
      }),
      60 + 4 + 8 + 6,
    );
    final potm = playerOfTheMatch({
      'x': {'points': 40, 'teamId': 'A'},
      'y': {'points': 40, 'teamId': 'B'},
    }, winnerTeamId: 'B');
    expect(potm!.key, 'y');
  });
}
