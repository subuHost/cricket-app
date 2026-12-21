/// Round-robin fixture generator (every team plays every other team once).
///
/// Uses the "circle method": one team stays fixed and the rest rotate, so
/// each round has every team playing at most once.
class Fixture {
  const Fixture(this.round, this.teamAId, this.teamBId, {this.group});

  final int round;
  final String teamAId;
  final String teamBId;

  /// Group name ("A", "B" ...) for group-stage fixtures, else null.
  final String? group;
}

List<Fixture> roundRobin(List<String> teamIds) {
  if (teamIds.length < 2) return const [];
  final teams = <String?>[...teamIds];
  if (teams.length.isOdd) teams.add(null); // A bye.
  final n = teams.length;
  final fixtures = <Fixture>[];

  for (var round = 0; round < n - 1; round++) {
    for (var i = 0; i < n ~/ 2; i++) {
      final home = teams[i];
      final away = teams[n - 1 - i];
      if (home != null && away != null) {
        // Alternate who is listed first so no team is always "team A".
        fixtures.add(
          round.isEven
              ? Fixture(round + 1, home, away)
              : Fixture(round + 1, away, home),
        );
      }
    }
    // Rotate every team except the first.
    teams.insert(1, teams.removeLast());
  }
  return fixtures;
}
