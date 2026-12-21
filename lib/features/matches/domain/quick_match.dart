/// Helpers for a quick match: two teams typed in on the spot, no saved
/// teams or player profiles needed.
abstract final class QuickMatch {
  /// Most player names a quick match accepts per team.
  static const maxPlayers = 11;

  /// A 2-3 letter short name: initials of several words ("Shivaji Nagar
  /// Strikers" -> "SNS"), or the first letters of one word ("Tigers" -> "TIG").
  static String shortName(String teamName) {
    final words = teamName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'T';
    final raw = words.length > 1
        ? words.take(3).map((w) => w.characters.first).join()
        : words.first.characters.take(3).join();
    return raw.toUpperCase();
  }

  /// Player names from what the person typed (one per line or separated by
  /// commas), topped up with "TIG 1", "TIG 2"... so there are exactly
  /// [count] players with different names.
  static List<String> playerNames(String typed, String short, int count) {
    final names = <String>[];
    for (final part in typed.split(RegExp(r'[\n,]'))) {
      final name = part.trim();
      if (name.isEmpty || names.contains(name)) continue;
      if (names.length == count) break;
      names.add(name);
    }
    var n = 1;
    while (names.length < count) {
      final name = '$short $n';
      n++;
      if (!names.contains(name)) names.add(name);
    }
    return names;
  }

  /// Ids for players of a quick match. They have no profile document, so
  /// the match counts for nobody's career stats.
  static String playerId(String matchId, String side, int index) =>
      'q_${matchId}_$side$index';

  static String teamId(String matchId, String side) => 'q_${matchId}_$side';
}

extension on String {
  Iterable<String> get characters => runes.map(String.fromCharCode);
}
