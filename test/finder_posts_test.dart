import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/finder/presentation/finder_page.dart';
import 'package:cricket_app/features/players/presentation/profile_page.dart';

void main() {
  group('weekly availability', () {
    test('keys round-trip and sort in week order', () {
      const slot = WeeklySlot(6, DaySlot.morning);
      expect(slot.key, 'sat_morning');
      expect(WeeklySlot.fromKey('sat_morning'), slot);
      final parsed = WeeklySlot.parseAll([
        'sun_night',
        'mon_evening',
        'sat_morning',
        'mon_evening',
        'funday_morning',
        'sat_brunch',
      ]);
      expect(parsed.map((s) => s.key), [
        'mon_evening',
        'sat_morning',
        'sun_night',
      ]);
      expect(WeeklySlot.maxSlots, 28, reason: 'firestore.rules allows 28');
    });

    test('saved on the player and read back', () {
      final p = Player(
        id: 'p1',
        name: 'Ravi',
        availability: const [
          WeeklySlot(7, DaySlot.morning),
          WeeklySlot(6, DaySlot.evening),
        ],
      );
      expect(p.toMap()['availability'], ['sat_evening', 'sun_morning']);
      final back = Player.fromMap('p1', p.toMap());
      expect(back.availability, p.availability);
      expect(Player.fromMap('p2', {'name': 'Old'}).availability, isEmpty);
    });

    test('summary groups slots by day', () {
      expect(
        availabilitySummary(const [
          WeeklySlot(6, DaySlot.morning),
          WeeklySlot(7, DaySlot.night),
          WeeklySlot(6, DaySlot.evening),
        ]),
        'Sat Morning, Evening · Sun Night',
      );
    });

    testWidgets('grid turns slots on and off', (tester) async {
      final selected = <WeeklySlot>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => AvailabilityGrid(
                selected: selected,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(Checkbox), findsNWidgets(28));
      // Row 1 is Monday; the first checkbox is Monday morning.
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(selected, {const WeeklySlot(1, DaySlot.morning)});
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();
      expect(selected, isEmpty);
    });
  });

  group('posts', () {
    test('round-trip through a Firestore map', () {
      final post = Post(
        id: 'x',
        type: PostType.needPlayers,
        authorId: 'u1',
        authorName: 'Asha',
        teamId: 't1',
        teamName: 'Tigers',
        locality: 'Baner',
        geohash5: 'te7u9',
        date: DateTime(2026, 12, 27),
        slot: DaySlot.evening,
        format: CricketFormat.tennisBall,
        skill: SkillLevel.beginner,
        playersNeeded: 2,
        note: 'Near the school ground',
      );
      final back = Post.fromMap('x', post.toMap());
      expect(back.toMap(), post.toMap());
      expect(back.expiresAt, DateTime(2026, 12, 28), reason: 'end of day');
      expect(postHeadline(back), 'Tigers needs 2 players');
    });

    test('"looking for a team" has no team and no player count', () {
      final post = Post(
        id: 'x',
        type: PostType.lookingForTeam,
        authorId: 'u1',
        authorName: 'Asha',
        date: DateTime(2026, 12, 27),
        playersNeeded: 4,
      );
      expect(post.toMap()['teamId'], isNull);
      expect(post.toMap()['playersNeeded'], 0);
      expect(post.title, 'Asha');
      expect(postHeadline(post), 'Asha is looking for a team');
    });

    test('open until the end of the day, or until closed', () {
      final post = Post(
        id: 'x',
        type: PostType.lookingForTeam,
        authorId: 'u1',
        authorName: 'Asha',
        date: DateTime(2026, 12, 27),
      );
      expect(post.isOpen(DateTime(2026, 12, 27, 23)), isTrue);
      expect(post.isOpen(DateTime(2026, 12, 28, 0, 1)), isFalse);
      post.closed = true;
      expect(post.isOpen(DateTime(2026, 12, 27, 9)), isFalse);
    });

    test('unknown or missing values fall back safely', () {
      final post = Post.fromMap('x', {'type': 'party', 'slot': 'midnight'});
      expect(post.type, PostType.needPlayers);
      expect(post.slot, DaySlot.morning);
      final reply = PostReply.fromMap('u2', {'status': 'maybe'});
      expect(reply.status, ReplyStatus.sent);
      expect(reply.uid, 'u2');
    });

    test('phone numbers are spotted, like in the security rules', () {
      for (final text in [
        'call 9876543210',
        '98765 43210',
        '+91 (987) 654-3210',
        '987.654.3210',
      ]) {
        expect(hasPhoneNumber(text), isTrue, reason: text);
      }
      for (final text in ['Match at 7, 20 overs', '2 players, Sat 27/12']) {
        expect(hasPhoneNumber(text), isFalse, reason: text);
      }
    });
  });

  test('day labels', () {
    final now = DateTime(2026, 12, 21, 18);
    expect(dayLabel(DateTime(2026, 12, 21), now: now), 'Today');
    expect(dayLabel(DateTime(2026, 12, 22), now: now), 'Tomorrow');
    expect(dayLabel(DateTime(2026, 12, 27), now: now), 'Sun 27/12');
  });
}
