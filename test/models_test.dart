import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/app/router.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';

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
}
