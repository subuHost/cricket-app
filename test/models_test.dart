import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/app/router.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:cricket_app/features/matches/domain/quick_match.dart';

void main() {
  group('MatchRules', () {
    test('round-trips through a Firestore map', () {
      const rules = MatchRules(
        wideRuns: 0,
        noBallRuns: 2,
        wideCountsAsBall: true,
        noBallCountsAsBall: true,
        lastManStanding: true,
      );
      final back = MatchRules.fromMap(rules.toMap());
      expect(back.toMap(), rules.toMap());
      expect(back.isStandard, isFalse);
    });

    test('falls back to standard rules for old matches', () {
      final rules = MatchRules.fromMap(const {});
      expect(rules.isStandard, isTrue);
    });
  });

  test('TeamRef round-trips through a Firestore map', () {
    const ref = TeamRef(id: 't1', name: 'Nagpur XI', shortName: 'NGP');
    final back = TeamRef.fromMap(ref.toMap());
    expect(back.toMap(), ref.toMap());
  });

  test('link paths', () {
    expect(AppRoutes.match('abc'), '/m/abc');
    expect(AppRoutes.tournament('xyz'), '/t/xyz');
  });

  group('undo across the innings break', () {
    CricketMatch match() => CricketMatch(
      id: 'm',
      code: '1',
      ownerId: 'o',
      teamA: const TeamRef(id: 'A', name: 'A', shortName: 'A'),
      teamB: const TeamRef(id: 'B', name: 'B', shortName: 'B'),
      overs: 2,
      battingFirstTeamId: 'A',
      secondInningsStarted: true,
    );
    Ball ball(int seq, int innings) => Ball(
      seq: seq,
      innings: innings,
      strikerId: 's$innings',
      nonStrikerId: 'n$innings',
      bowlerId: 'b$innings',
      batRuns: 1,
    );

    test('removing a 1st-innings ball reopens the 1st innings', () {
      final balls = [ball(1, 0), ball(2, 0)];
      final state = MatchScoring.afterRemoving(match(), balls.last, [
        balls.first,
      ]);
      expect(state.innings.length, 1);
      expect(state.innings.first.isComplete, isFalse);
    });

    test('removing the first 2nd-innings ball keeps the 2nd innings', () {
      final balls = [ball(1, 0), ball(2, 1)];
      final state = MatchScoring.afterRemoving(match(), balls.last, [
        balls.first,
      ]);
      expect(state.innings.length, 2);
    });
  });

  group('super over and revised target', () {
    CricketMatch tied({int started = 2}) => CricketMatch(
      id: 'm',
      code: '1',
      ownerId: 'o',
      teamA: const TeamRef(id: 'A', name: 'A', shortName: 'A'),
      teamB: const TeamRef(id: 'B', name: 'B', shortName: 'B'),
      overs: 1,
      playersPerSide: 3,
      battingFirstTeamId: 'A',
      inningsStarted: started,
    );
    List<Ball> overOf(int innings, int firstSeq, String side) => [
      for (var i = 0; i < 6; i++)
        Ball(
          seq: firstSeq + i,
          innings: innings,
          strikerId: '${side}1',
          nonStrikerId: '${side}2',
          bowlerId: 'x',
          batRuns: 1,
        ),
    ];

    test('old documents without inningsStarted read as 1 or 2', () {
      expect(tied(started: 1).inningsStarted, 1);
      final old = CricketMatch(
        id: 'm',
        code: '1',
        ownerId: 'o',
        teamA: const TeamRef(id: 'A', name: 'A', shortName: 'A'),
        teamB: const TeamRef(id: 'B', name: 'B', shortName: 'B'),
        secondInningsStarted: true,
      );
      expect(old.inningsStarted, 2);
      expect(old.toMap()['inningsStarted'], 2);
    });

    test('the revision reaches the engine config', () {
      final m = tied()
        ..revisedOvers = 1
        ..revisedTarget = 9;
      expect(m.config.revisedTarget, 9);
      expect(m.toMap()['revisedTarget'], 9);
    });

    test('undoing the first super-over ball keeps the super over open', () {
      final m = tied(started: 3);
      final balls = [
        ...overOf(0, 1, 'a'),
        ...overOf(1, 7, 'b'),
        Ball(
          seq: 13,
          innings: 2,
          strikerId: 'b1',
          nonStrikerId: 'b2',
          bowlerId: 'a1',
          batRuns: 4,
        ),
      ];
      final state = MatchScoring.afterRemoving(
        m,
        balls.last,
        balls.sublist(0, 12),
      );
      expect(state.innings.length, 3);
    });

    test('undoing the last ball of a tied match drops the unstarted super '
        'over', () {
      final m = tied(started: 3);
      final balls = [...overOf(0, 1, 'a'), ...overOf(1, 7, 'b')];
      final state = MatchScoring.afterRemoving(
        m,
        balls.last,
        balls.sublist(0, 11),
      );
      expect(state.innings.length, 2);
      expect(state.isComplete, isFalse);
    });

    test('par target for a cut chase', () {
      final m = tied();
      final state = MatchScoring.stateFor(m, overOf(0, 1, 'a'));
      expect(MatchScoring.parTarget(m, state, 1), 7);
    });
  });

  group('quick match', () {
    test('short names', () {
      expect(QuickMatch.shortName('Shivaji Nagar Strikers'), 'SNS');
      expect(QuickMatch.shortName('Tigers'), 'TIG');
      expect(QuickMatch.shortName('  '), 'T');
      expect(QuickMatch.shortName('शेर'), 'शेर');
    });

    test('player names are typed names topped up to the team size', () {
      expect(QuickMatch.playerNames('Ravi, Amit\nRavi\n\nSunil', 'TIG', 5), [
        'Ravi',
        'Amit',
        'Sunil',
        'TIG 1',
        'TIG 2',
      ]);
      expect(QuickMatch.playerNames('a,b,c,d', 'X', 2), ['a', 'b']);
      expect(QuickMatch.playerNames('TIG 1', 'TIG', 2), ['TIG 1', 'TIG 2']);
    });
  });
}
