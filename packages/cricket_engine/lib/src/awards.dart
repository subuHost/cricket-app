/// Most Valuable Player points and awards. Pure Dart, tested.
///
/// Points per match (shown in the app so players can see how it works):
/// * Batting: 1 per run, +1 per four, +2 per six, +4 for 30+, +8 for 50+,
///   +16 for 100+ (only the highest milestone counts).
/// * Bowling: 20 per wicket, +4 for 3 wickets, +8 for 5+, 8 per maiden, and
///   an economy bonus after 2+ overs: +6 under 5 an over, +4 under 6, +2 under 7.
/// * Fielding: 8 per catch, 12 per stumping, 8 per run out.
int mvpPoints(Map<String, dynamic> s) {
  int v(String k) => (s[k] as num?)?.toInt() ?? 0;
  var p = 0;
  final runs = v('runs');
  p += runs + v('fours') + 2 * v('sixes');
  if (runs >= 100) {
    p += 16;
  } else if (runs >= 50) {
    p += 8;
  } else if (runs >= 30) {
    p += 4;
  }
  final wickets = v('wickets');
  p += 20 * wickets + 8 * v('maidens');
  if (wickets >= 5) {
    p += 8;
  } else if (wickets >= 3) {
    p += 4;
  }
  final balls = v('ballsBowled');
  if (balls >= 12) {
    final economy = v('runsConceded') * 6 / balls;
    if (economy < 5) {
      p += 6;
    } else if (economy < 6) {
      p += 4;
    } else if (economy < 7) {
      p += 2;
    }
  }
  p += 8 * v('catches') + 12 * v('stumpings') + 8 * v('runOuts');
  return p;
}

/// Player of the match: most points; a tie goes to the winning team.
MapEntry<String, Map<String, dynamic>>? playerOfTheMatch(
  Map<String, Map<String, dynamic>> stats, {
  String? winnerTeamId,
}) {
  MapEntry<String, Map<String, dynamic>>? best;
  for (final e in stats.entries) {
    if (best == null) {
      best = e;
      continue;
    }
    final a = (e.value['points'] as num?) ?? 0;
    final b = (best.value['points'] as num?) ?? 0;
    if (a > b ||
        (a == b &&
            e.value['teamId'] == winnerTeamId &&
            best.value['teamId'] != winnerTeamId)) {
      best = e;
    }
  }
  return best;
}
