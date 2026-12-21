import 'package:flutter_test/flutter_test.dart';

import 'package:cricket_app/core/location/geohash.dart';
import 'package:cricket_app/core/location/localities.dart';
import 'package:cricket_app/core/models.dart';

void main() {
  group('geohash', () {
    test('matches the reference value', () {
      expect(encodeGeohash(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
    });

    test('players get only 5 characters', () {
      final code = coarseGeohash(18.5074, 73.8077);
      expect(code, hasLength(5));
      expect(geohashPattern.hasMatch(code), isTrue);
      expect(encodeGeohash(18.5074, 73.8077, precision: 8), startsWith(code));
    });
  });

  group('localities', () {
    test('names are unique and all in Pune for now', () {
      final names = localities.map((l) => l.name).toSet();
      expect(names, hasLength(localities.length));
      expect(localities.every((l) => l.city == 'Pune'), isTrue);
    });

    test('nearest locality to a point, and none far away', () {
      expect(nearestLocality(18.508, 73.807)?.name, 'Kothrud');
      expect(nearestLocality(19.0760, 72.8777), isNull, reason: 'Mumbai');
    });
  });

  group('player finder fields', () {
    test('round-trip through a Firestore map', () {
      final p = Player(
        id: 'p1',
        name: 'Ravi',
        locality: 'Baner',
        geohash5: 'te7u9',
        skill: SkillLevel.intermediate,
        ageGroup: AgeGroup.adult,
        formats: [CricketFormat.tennisBall, CricketFormat.t20],
        discoverable: true,
      );
      final back = Player.fromMap('p1', p.toMap());
      expect(back.toMap(), p.toMap());
      expect(back.searchable, isTrue);
    });

    test('older profiles without the fields still load', () {
      final p = Player.fromMap('p1', {'name': 'Old'});
      expect(p.locality, '');
      expect(p.skill, isNull);
      expect(p.formats, isEmpty);
      expect(p.searchable, isFalse);
    });

    test('unknown values are ignored', () {
      final p = Player.fromMap('p1', {
        'skill': 'legend',
        'ageGroup': 'baby',
        'formats': ['t20', 'hundred'],
      });
      expect(p.skill, isNull);
      expect(p.ageGroup, isNull);
      expect(p.formats, [CricketFormat.t20]);
    });

    test('under-18 players and unknown ages are never searchable', () {
      for (final age in [
        AgeGroup.under14,
        AgeGroup.under16,
        AgeGroup.under18,
      ]) {
        final p = Player(
          id: 'p',
          name: 'Kid',
          ageGroup: age,
          discoverable: true,
        );
        expect(p.searchable, isFalse, reason: age.name);
        expect(p.finderMap()['discoverable'], isFalse);
      }
      expect(
        Player(id: 'p', name: 'X', discoverable: true).searchable,
        isFalse,
      );
      expect(
        Player(
          id: 'p',
          name: 'X',
          ageGroup: AgeGroup.over40,
          discoverable: true,
        ).searchable,
        isTrue,
      );
    });
  });

  group('team admins', () {
    test('older teams: the owner is the only admin', () {
      final t = Team.fromMap('t1', {'name': 'Tigers', 'ownerId': 'o'});
      expect(t.isAdmin('o'), isTrue);
      expect(t.isAdmin('x'), isFalse);
      expect(t.isAdmin(null), isFalse);
      expect(t.toMap()['admins'], ['o']);
    });

    test('admins are saved with the owner first and no repeats', () {
      final t = Team.fromMap('t1', {
        'name': 'Tigers',
        'ownerId': 'o',
        'admins': ['a', 'o'],
        'recruiting': true,
        'locality': 'Wakad',
        'geohash5': 'te7ud',
      });
      expect(t.isAdmin('a'), isTrue);
      expect(t.toMap()['admins'], ['o', 'a']);
      expect(Team.fromMap('t1', t.toMap()).toMap(), t.toMap());
    });
  });
}
