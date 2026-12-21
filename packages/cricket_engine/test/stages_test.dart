import 'package:cricket_engine/cricket_engine.dart';
import 'package:test/test.dart';

PointsRow row(String id, int points, {int runsFor = 0}) => PointsRow(id)
  ..points = points
  ..runsFor = runsFor
  ..ballsFaced = 60
  ..ballsBowled = 60;

void main() {
  group('drawGroups', () {
    test('snakes teams so top teams are spread out', () {
      final g = drawGroups(['1', '2', '3', '4', '5', '6', '7', '8'], 2);
      expect(g.map((x) => x.name), ['A', 'B']);
      expect(g[0].teamIds, ['1', '4', '5', '8']);
      expect(g[1].teamIds, ['2', '3', '6', '7']);
    });

    test('uneven counts differ by at most one', () {
      final g = drawGroups(List.generate(10, (i) => '$i'), 3);
      expect(g.map((x) => x.teamIds.length), [3, 3, 4]);
      expect(g.expand((x) => x.teamIds).toSet().length, 10);
    });

    test('never makes more groups than teams', () {
      expect(drawGroups(['a', 'b'], 5).length, 2);
      expect(drawGroups(const [], 3).length, 1);
    });

    test('round-trips through a map', () {
      final g = Group.fromMap(const Group('B', ['x', 'y']).toMap());
      expect(g.name, 'B');
      expect(g.teamIds, ['x', 'y']);
    });
  });

  test('groupFixtures plays everyone in a group once, groups in step', () {
    final fixtures = groupFixtures(const [
      Group('A', ['a1', 'a2', 'a3', 'a4']),
      Group('B', ['b1', 'b2', 'b3']),
    ]);
    expect(fixtures.where((f) => f.group == 'A').length, 6);
    expect(fixtures.where((f) => f.group == 'B').length, 3);
    for (final f in fixtures) {
      expect(f.teamAId[0], f.group!.toLowerCase());
      expect(f.teamBId[0], f.group!.toLowerCase());
    }
    final rounds = fixtures.map((f) => f.round).toList();
    expect(rounds, [...rounds]..sort());
  });

  group('knockoutSeeds', () {
    test('two groups cross over: A1 v B2 and B1 v A2', () {
      final seeds = knockoutSeeds([
        [row('A1', 6), row('A2', 4), row('A3', 0)],
        [row('B1', 6), row('B2', 2), row('B3', 0)],
      ], 2);
      expect(seeds, ['A1', 'B1', 'A2', 'B2']);
      final semis = Knockout.bracket(seeds, const {}).first;
      expect([semis[0].teamAId, semis[0].teamBId], ['A1', 'B2']);
      expect([semis[1].teamAId, semis[1].teamBId], ['B1', 'A2']);
    });

    test('teams in the same place are ordered by points then NRR', () {
      final seeds = knockoutSeeds([
        [row('A1', 4, runsFor: 100)],
        [row('B1', 4, runsFor: 120)],
        [row('C1', 6)],
      ], 1);
      expect(seeds, ['C1', 'B1', 'A1']);
    });

    test('a group smaller than the qualifier count gives what it has', () {
      expect(
        knockoutSeeds([
          [row('A1', 2)],
          [row('B1', 2), row('B2', 0)],
        ], 2),
        ['A1', 'B1', 'B2'],
      );
    });
  });

  group('Knockout', () {
    test('seed order keeps 1 and 2 apart until the final', () {
      expect(Knockout.seedOrder(2), [1, 2]);
      expect(Knockout.seedOrder(4), [1, 4, 2, 3]);
      expect(Knockout.seedOrder(8), [1, 8, 4, 5, 2, 7, 3, 6]);
    });

    test('round names', () {
      expect(Knockout.rounds(8), 3);
      expect(Knockout.rounds(6), 3);
      expect(Knockout.rounds(2), 1);
      expect(Knockout.roundName(1, 3), 'Quarter-final');
      expect(Knockout.roundName(2, 3), 'Semi-final');
      expect(Knockout.roundName(3, 3), 'Final');
      expect(Knockout.roundName(1, 4), 'Round of 16');
    });

    test('two teams play just a final', () {
      final b = Knockout.bracket(['x', 'y'], const {});
      expect(b.length, 1);
      expect(b.single.single.ready, isTrue);
      expect(Knockout.champion(b), isNull);
      final done = Knockout.bracket(
        ['x', 'y'],
        {Knockout.key(1, 0): const KnockoutOutcome(winnerTeamId: 'y')},
      );
      expect(Knockout.champion(done), 'y');
    });

    test('winners move on round by round', () {
      final seeds = ['s1', 's2', 's3', 's4'];
      var b = Knockout.bracket(seeds, const {});
      expect(b[1].single.ready, isFalse);
      b = Knockout.bracket(seeds, {
        Knockout.key(1, 0): const KnockoutOutcome(winnerTeamId: 's4'),
      });
      expect(b[1].single.teamAId, 's4');
      expect(b[1].single.teamBId, isNull);
      expect(b[1].single.ready, isFalse);
      b = Knockout.bracket(seeds, {
        Knockout.key(1, 0): const KnockoutOutcome(winnerTeamId: 's4'),
        Knockout.key(1, 1): const KnockoutOutcome(winnerTeamId: 's2'),
      });
      // The better seed is listed first in the final.
      expect([b[1].single.teamAId, b[1].single.teamBId], ['s2', 's4']);
      expect(b[1].single.ready, isTrue);
    });

    test('six teams: the top two seeds get byes', () {
      final seeds = ['1', '2', '3', '4', '5', '6'];
      final b = Knockout.bracket(seeds, const {});
      expect(b.length, 3);
      final first = b.first;
      expect(first.where((t) => t.bye).map((t) => t.teamAId), ['1', '2']);
      expect(
        first.where((t) => t.ready).map((t) => '${t.teamAId}v${t.teamBId}'),
        ['4v5', '3v6'],
      );
      // Seed 1 already waits in the semi-final.
      expect(b[1][0].teamAId, '1');
      expect(b[1][0].teamBId, isNull);
    });

    test('no result: the higher seed goes through', () {
      final b = Knockout.bracket(
        ['top', 'low'],
        {Knockout.key(1, 0): const KnockoutOutcome()},
      );
      expect(Knockout.champion(b), 'top');
    });

    test('a winner who is not in the tie is ignored', () {
      final b = Knockout.bracket(
        ['top', 'low'],
        {Knockout.key(1, 0): const KnockoutOutcome(winnerTeamId: 'other')},
      );
      expect(Knockout.champion(b), 'top');
    });

    test('fewer than two teams has no bracket', () {
      expect(Knockout.bracket(['only'], const {}), isEmpty);
    });
  });
}
