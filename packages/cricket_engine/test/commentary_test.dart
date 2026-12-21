import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

const cfg = MatchConfig(
  teamAId: 'A',
  teamBId: 'B',
  battingFirstTeamId: 'A',
  overs: 2,
  playersPerSide: 5,
);

const names = {
  'a1': 'Rohit',
  'a2': 'Virat',
  'a3': 'Shreyas',
  'a4': 'Rahul',
  'b1': 'Bumrah',
  'b2': 'Shami',
  'b3': 'Jadeja',
};
const teams = {'A': 'Pune Strikers', 'B': 'Kothrud XI'};

/// Builds balls with running numbers; each entry is (striker, nonStriker,
/// bowler) plus the fields that change.
class _Balls {
  _Balls(this.innings);
  final int innings;
  final list = <Ball>[];
  int seq = 0;

  void add(
    String striker,
    String nonStriker,
    String bowler, {
    int bat = 0,
    ExtraType extra = ExtraType.none,
    int extraRuns = 0,
    Wicket? wicket,
    bool event = false,
  }) => list.add(
    Ball(
      seq: ++seq,
      innings: innings,
      strikerId: striker,
      nonStrikerId: nonStriker,
      bowlerId: bowler,
      batRuns: bat,
      extra: extra,
      extraRuns: extraRuns,
      wicket: wicket,
      isEvent: event,
    ),
  );
}

List<CommentaryLine> linesFor(List<Ball> balls, {MatchConfig config = cfg}) =>
    ScoringEngine.replay(config, balls).commentary;

String en(CommentaryLine l) => Commentary.resolve(l.en, names, teams);
String hi(CommentaryLine l) => Commentary.resolve(l.hi, names, teams);

void main() {
  test('describes runs, boundaries and extras with names filled in', () {
    final b = _Balls(0)
      ..add('a1', 'a2', 'b1')
      ..add('a1', 'a2', 'b1', bat: 4)
      ..add('a1', 'a2', 'b1', bat: 6)
      ..add('a1', 'a2', 'b1', extra: ExtraType.wide)
      ..add('a1', 'a2', 'b1', extra: ExtraType.noBall, bat: 4)
      ..add('a1', 'a2', 'b1', extra: ExtraType.legBye, extraRuns: 2);
    final lines = linesFor(b.list);
    expect(lines, hasLength(6));
    expect(en(lines[0]), startsWith('Bumrah to Rohit,'));
    expect(en(lines[1]), contains('FOUR!'));
    expect(hi(lines[1]), contains('चौका!'));
    expect(lines[1].moments, {CommentaryMoment.four});
    expect(lines[1].isKey, isFalse);
    expect(en(lines[2]), contains('SIX!'));
    expect(hi(lines[2]), contains('छक्का!'));
    expect(en(lines[3]), endsWith('wide.'));
    expect(hi(lines[3]), contains('वाइड'));
    expect(en(lines[4]), contains('no ball, and FOUR!'));
    expect(en(lines[5]), contains('2 leg byes.'));
  });

  test('over numbers: a wide keeps the number of the ball bowled again', () {
    final b = _Balls(0)
      ..add('a1', 'a2', 'b1')
      ..add('a1', 'a2', 'b1', extra: ExtraType.wide)
      ..add('a1', 'a2', 'b1');
    expect(linesFor(b.list).map((l) => l.over), ['0.1', '0.2', '0.2']);
  });

  test('wicket line names the fielder and the batter\'s score', () {
    final b = _Balls(0)
      ..add('a1', 'a2', 'b1', bat: 4)
      ..add(
        'a1',
        'a2',
        'b1',
        wicket: const Wicket(
          kind: WicketKind.caught,
          playerOutId: 'a1',
          fielderId: 'b3',
        ),
      );
    final line = linesFor(b.list).last;
    expect(en(line), contains('OUT! Caught by Jadeja. Rohit 4 (2).'));
    expect(hi(line), contains('आउट! Jadeja ने कैच पकड़ा।'));
    expect(line.moments, contains(CommentaryMoment.wicket));
    expect(line.isKey, isTrue);
  });

  test('end of over gives the over\'s runs, the score and maidens', () {
    final b = _Balls(0);
    for (var i = 0; i < 6; i++) {
      b.add('a1', 'a2', 'b1');
    }
    b
      ..add('a2', 'a1', 'b2', bat: 4)
      ..add('a2', 'a1', 'b2', bat: 1)
      ..add('a1', 'a2', 'b2', extra: ExtraType.wide)
      ..add('a1', 'a2', 'b2')
      ..add('a1', 'a2', 'b2')
      ..add('a1', 'a2', 'b2')
      ..add('a1', 'a2', 'b2', bat: 2);
    final lines = linesFor(b.list);
    expect(en(lines[5]), contains('End of over 1: 0 runs, Pune Strikers 0/0.'));
    expect(en(lines[5]), contains('Maiden over.'));
    expect(hi(lines[5]), contains('मेडन ओवर।'));
    final last = lines.last;
    expect(en(last), contains('End of over 2: 8 runs, Pune Strikers 8/0.'));
    expect(en(last), isNot(contains('Maiden')));
    // 2 overs done: the innings is over.
    expect(en(last), contains('End of innings: Pune Strikers 8/0 (2.0 ov).'));
    expect(last.moments, contains(CommentaryMoment.inningsEnd));
  });

  test('fifty, hat-trick and five wickets are key moments', () {
    const long = MatchConfig(
      teamAId: 'A',
      teamBId: 'B',
      battingFirstTeamId: 'A',
      overs: 10,
      playersPerSide: 11,
    );
    final b = _Balls(0);
    for (var i = 0; i < 9; i++) {
      b.add('a1', 'a2', i < 6 ? 'b1' : 'b2', bat: 6);
    }
    final fifty = linesFor(b.list, config: long)[8];
    expect(en(fifty), contains('Fifty for Rohit! 54 off 9 balls.'));
    expect(hi(fifty), contains('Rohit का अर्धशतक!'));
    expect(fifty.moments, contains(CommentaryMoment.fifty));

    final w = _Balls(0);
    final batters = ['a1', 'a3', 'a4', 'a5', 'a6', 'a7'];
    for (var i = 0; i < 5; i++) {
      w.add(
        batters[i],
        'a2',
        'b1',
        wicket: Wicket(kind: WicketKind.bowled, playerOutId: batters[i]),
      );
    }
    final lines = linesFor(w.list, config: long);
    expect(en(lines[1]), contains('Bumrah is on a hat-trick.'));
    expect(en(lines[2]), contains('HAT-TRICK for Bumrah!'));
    expect(lines[2].moments, contains(CommentaryMoment.hatTrick));
    expect(en(lines[4]), contains('Five wickets for Bumrah!'));
    expect(hi(lines[4]), contains('Bumrah के 5 विकेट!'));
  });

  test('a run out breaks the bowler\'s hat-trick streak', () {
    final b = _Balls(0)
      ..add(
        'a1',
        'a2',
        'b1',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a1'),
      )
      ..add(
        'a3',
        'a2',
        'b1',
        wicket: const Wicket(kind: WicketKind.runOut, playerOutId: 'a3'),
      )
      ..add(
        'a4',
        'a2',
        'b1',
        wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a4'),
      );
    final text = linesFor(b.list).map(en).join('\n');
    expect(text, isNot(contains('hat-trick')));
  });

  test('chase end says who won the innings battle', () {
    final first = _Balls(0)..add('a1', 'a2', 'b1', bat: 4);
    final state1 = ScoringEngine.replay(
      const MatchConfig(
        teamAId: 'A',
        teamBId: 'B',
        battingFirstTeamId: 'A',
        overs: 1,
        playersPerSide: 2,
      ),
      [
        ...first.list,
        Ball(
          seq: 2,
          innings: 0,
          strikerId: 'a1',
          nonStrikerId: 'a2',
          bowlerId: 'b1',
          wicket: const Wicket(kind: WicketKind.bowled, playerOutId: 'a1'),
        ),
        const Ball(
          seq: 3,
          innings: 1,
          strikerId: 'b1',
          nonStrikerId: 'b2',
          bowlerId: 'a1',
          batRuns: 6,
        ),
      ],
    );
    final innEnd = state1.commentary[1];
    expect(en(innEnd), contains('End of innings: Pune Strikers 4/1 (0.2 ov).'));
    final chase = state1.commentary.last;
    expect(en(chase), contains('Kothrud XI reach the target!'));
    expect(hi(chase), contains('Kothrud XI ने लक्ष्य हासिल किया!'));
  });

  test('retirements get their own line', () {
    final b = _Balls(0)
      ..add('a1', 'a2', 'b1')
      ..add(
        'a2',
        'a1',
        'b1',
        event: true,
        wicket: const Wicket(kind: WicketKind.retiredHurt, playerOutId: 'a1'),
      );
    final line = linesFor(b.list).last;
    expect(en(line), 'Rohit retires hurt.');
    expect(hi(line), 'Rohit रिटायर्ड हर्ट।');
    expect(line.over, '0.2');
  });

  test('live.recent keeps the last 6 lines, newest first', () {
    final b = _Balls(0);
    for (var i = 0; i < 9; i++) {
      b.add('a1', 'a2', i < 6 ? 'b1' : 'b2', bat: i == 8 ? 4 : 0);
    }
    final state = ScoringEngine.replay(cfg, b.list);
    final live = MatchSnapshot(
      state: state,
      names: names,
      teamNames: teams,
      teamShortNames: const {'A': 'PUN', 'B': 'KOT'},
    ).buildLive();
    final recent = live['recent'] as List;
    expect(recent, hasLength(6));
    expect(recent.first['seq'], 9);
    expect(recent.first['over'], '1.3');
    expect(recent.first['en'], contains('Shami to Rohit, FOUR!'));
    expect(recent.first['hi'], contains('चौका'));
    expect(recent.last['seq'], 4);
  });
}
