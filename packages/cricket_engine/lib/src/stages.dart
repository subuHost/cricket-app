// Tournament stages: groups that play a round robin, then a knockout bracket
// seeded from the group tables. Pure Dart, tested.

import 'fixtures.dart';
import 'points_table.dart';

/// A group of teams that each play the others once.
class Group {
  const Group(this.name, this.teamIds);

  /// "A", "B", ...
  final String name;
  final List<String> teamIds;

  Map<String, dynamic> toMap() => {'name': name, 'teamIds': teamIds};

  static Group fromMap(Map<String, dynamic> m) => Group(
    m['name'] as String? ?? '',
    [for (final id in (m['teamIds'] as List? ?? const [])) id as String],
  );
}

/// "A" for 0, "B" for 1, and so on.
String groupName(int index) => String.fromCharCode(65 + index);

/// Splits teams into [groupCount] groups of near-equal size.
///
/// Teams are dealt in a snake (A B C C B A A B C ...), so if the list is in
/// order of strength the strong teams are spread across the groups. Shuffle
/// the list first for a random draw.
List<Group> drawGroups(List<String> teamIds, int groupCount) {
  final count = groupCount.clamp(1, teamIds.isEmpty ? 1 : teamIds.length);
  final groups = List.generate(count, (_) => <String>[]);
  for (var i = 0; i < teamIds.length; i++) {
    final lap = i ~/ count;
    final pos = i % count;
    groups[lap.isEven ? pos : count - 1 - pos].add(teamIds[i]);
  }
  return [for (var g = 0; g < count; g++) Group(groupName(g), groups[g])];
}

/// Round-robin fixtures inside each group. Round 1 of every group comes
/// first, then round 2, so groups progress together.
List<Fixture> groupFixtures(List<Group> groups) {
  final all = <Fixture>[
    for (final g in groups)
      for (final f in roundRobin(g.teamIds))
        Fixture(f.round, f.teamAId, f.teamBId, group: g.name),
  ];
  final order = {for (final (i, g) in groups.indexed) g.name: i};
  all.sort((a, b) {
    final r = a.round.compareTo(b.round);
    return r != 0 ? r : order[a.group]!.compareTo(order[b.group]!);
  });
  return all;
}

/// Teams that go through to the knockouts, best seed first.
///
/// [standings] holds each group's sorted points table (as returned by
/// [PointsTable.build]). All group winners are seeded above all runners-up,
/// and so on; teams in the same position are ordered by points, then net
/// run rate. With two groups this gives A1 v B2 and B1 v A2 in the semis.
List<String> knockoutSeeds(List<List<PointsRow>> standings, int perGroup) {
  final seeds = <String>[];
  for (var place = 0; place < perGroup; place++) {
    final level = [
      for (final table in standings)
        if (place < table.length) table[place],
    ];
    // A stable sort keeps the group order when points and NRR are equal.
    final indexed = level.indexed.toList()
      ..sort((x, y) {
        final p = y.$2.points.compareTo(x.$2.points);
        if (p != 0) return p;
        final n = y.$2.netRunRate.compareTo(x.$2.netRunRate);
        return n != 0 ? n : x.$1.compareTo(y.$1);
      });
    seeds.addAll(indexed.map((e) => e.$2.teamId));
  }
  return seeds;
}

/// The result of a finished knockout match. [winnerTeamId] is null when the
/// match was abandoned or tied without a super over: then the higher seed
/// goes through.
class KnockoutOutcome {
  const KnockoutOutcome({this.winnerTeamId});

  final String? winnerTeamId;
}

/// One pairing in the bracket.
class KnockoutTie {
  const KnockoutTie({
    required this.round,
    required this.slot,
    this.teamAId,
    this.teamBId,
    this.winnerId,
    this.bye = false,
  });

  /// 1 for the first knockout round; the last round is the final.
  final int round;

  /// Position in the round, from 0 at the top of the bracket.
  final int slot;

  /// The higher seed. Null while the team is still to be decided.
  final String? teamAId;
  final String? teamBId;

  /// Who goes through, once known.
  final String? winnerId;

  /// Only [teamAId] is in this tie and goes through without playing.
  final bool bye;

  /// Both teams are known and they must play.
  bool get ready => !bye && teamAId != null && teamBId != null;
}

class Knockout {
  /// Key for a tie in the results map passed to [bracket].
  static String key(int round, int slot) => '$round:$slot';

  /// Smallest power of two that holds [teams] teams.
  static int size(int teams) {
    var n = 1;
    while (n < teams) {
      n *= 2;
    }
    return n;
  }

  /// Seed numbers (1-based) in bracket order, so seeds 1 and 2 can only meet
  /// in the final: 4 teams give 1 4 2 3, 8 give 1 8 4 5 2 7 3 6.
  static List<int> seedOrder(int size) {
    var order = [1];
    while (order.length < size) {
      final n = order.length * 2;
      order = [
        for (final s in order) ...[s, n + 1 - s],
      ];
    }
    return order;
  }

  /// Number of rounds, the last being the final.
  static int rounds(int teams) {
    var r = 0;
    for (var n = size(teams); n > 1; n ~/= 2) {
      r++;
    }
    return r;
  }

  /// Every round of the bracket for [seeds] (best first), filled in from
  /// [results] (keyed by [key]). Top seeds get byes when the number of teams
  /// is not a power of two.
  static List<List<KnockoutTie>> bracket(
    List<String> seeds,
    Map<String, KnockoutOutcome> results,
  ) {
    if (seeds.length < 2) return const [];
    final rank = {for (final (i, id) in seeds.indexed) id: i};
    final n = size(seeds.length);
    final order = seedOrder(n);
    // Teams entering the current round, two per tie; null = not yet known.
    var entrants = <String?>[
      for (final s in order) s <= seeds.length ? seeds[s - 1] : null,
    ];
    final rounds = <List<KnockoutTie>>[];
    for (var round = 1; entrants.length > 1; round++) {
      final ties = <KnockoutTie>[];
      final next = <String?>[];
      for (var slot = 0; slot < entrants.length ~/ 2; slot++) {
        final a = entrants[slot * 2];
        final b = entrants[slot * 2 + 1];
        // Byes only happen in round 1, where an empty place is a bye.
        if (round == 1 && (a == null || b == null)) {
          final team = a ?? b;
          ties.add(
            KnockoutTie(
              round: round,
              slot: slot,
              teamAId: team,
              winnerId: team,
              bye: true,
            ),
          );
          next.add(team);
          continue;
        }
        String? winner;
        final outcome = results[key(round, slot)];
        if (a != null && b != null && outcome != null) {
          final w = outcome.winnerTeamId;
          winner = (w == a || w == b) ? w : (rank[a]! <= rank[b]! ? a : b);
        }
        // Keep the higher seed as team A.
        final aFirst = a == null || b == null || rank[a]! <= rank[b]!;
        ties.add(
          KnockoutTie(
            round: round,
            slot: slot,
            teamAId: aFirst ? a : b,
            teamBId: aFirst ? b : a,
            winnerId: winner,
          ),
        );
        next.add(winner);
      }
      rounds.add(ties);
      entrants = next;
    }
    return rounds;
  }

  /// The tournament winner, once the final is decided.
  static String? champion(List<List<KnockoutTie>> bracket) =>
      bracket.isEmpty ? null : bracket.last.single.winnerId;

  /// English name of a round: "Final", "Semi-final", "Quarter-final",
  /// "Round of 16" ...
  static String roundName(int round, int totalRounds) {
    final teams = 1 << (totalRounds - round + 1);
    return switch (teams) {
      2 => 'Final',
      4 => 'Semi-final',
      8 => 'Quarter-final',
      _ => 'Round of $teams',
    };
  }
}
