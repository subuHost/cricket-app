import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/app/router.dart';
import 'package:cricket_app/core/models.dart';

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
}
