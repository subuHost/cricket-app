import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';

// ---------------------------------------------------------------------------
// Players
// ---------------------------------------------------------------------------

enum PlayingRole { batter, bowler, allRounder, wicketKeeper }

class PlayerStats {
  int matches = 0;
  int innings = 0;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  int notOuts = 0;
  int highest = 0;
  int fifties = 0;
  int hundreds = 0;
  int ballsBowled = 0;
  int runsConceded = 0;
  int wickets = 0;
  int bestWickets = 0;
  int bestRuns = 0;

  double get average {
    final outs = innings - notOuts;
    return outs <= 0 ? runs.toDouble() : runs / outs;
  }

  double get strikeRate => balls == 0 ? 0 : runs * 100 / balls;
  double get economy => ballsBowled == 0 ? 0 : runsConceded * 6 / ballsBowled;
  String get bestBowling =>
      bestWickets == 0 && bestRuns == 0 ? '-' : '$bestWickets/$bestRuns';

  static PlayerStats fromMap(Map<String, dynamic> m) => PlayerStats()
    ..matches = readInt(m['matches'])
    ..innings = readInt(m['innings'])
    ..runs = readInt(m['runs'])
    ..balls = readInt(m['balls'])
    ..fours = readInt(m['fours'])
    ..sixes = readInt(m['sixes'])
    ..notOuts = readInt(m['notOuts'])
    ..highest = readInt(m['highest'])
    ..fifties = readInt(m['fifties'])
    ..hundreds = readInt(m['hundreds'])
    ..ballsBowled = readInt(m['ballsBowled'])
    ..runsConceded = readInt(m['runsConceded'])
    ..wickets = readInt(m['wickets'])
    ..bestWickets = readInt(m['bestWickets'])
    ..bestRuns = readInt(m['bestRuns']);
}

/// A public player profile. Phone numbers are private: they live only in
/// `users/{uid}` and in the `phoneIndex` lookup, never on this document.
class Player {
  Player({
    required this.id,
    required this.name,
    this.city = '',
    this.role = PlayingRole.batter,
    this.battingStyle = 'Right-hand bat',
    this.bowlingStyle = '',
    this.userId,
    this.createdBy = '',
    PlayerStats? stats,
  }) : stats = stats ?? PlayerStats();

  final String id;
  String name;
  String city;
  PlayingRole role;
  String battingStyle;
  String bowlingStyle;
  String? userId;
  String createdBy;
  final PlayerStats stats;

  Map<String, dynamic> toMap() => {
    'name': name,
    'nameLower': name.toLowerCase(),
    'city': city,
    'role': role.name,
    'battingStyle': battingStyle,
    'bowlingStyle': bowlingStyle,
    'userId': userId,
    'createdBy': createdBy,
  };

  static Player fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Player(
      id: doc.id,
      name: m['name'] as String? ?? '',
      city: m['city'] as String? ?? '',
      role: PlayingRole.values.asNameMap()[m['role']] ?? PlayingRole.batter,
      battingStyle: m['battingStyle'] as String? ?? '',
      bowlingStyle: m['bowlingStyle'] as String? ?? '',
      userId: m['userId'] as String?,
      createdBy: m['createdBy'] as String? ?? '',
      stats: PlayerStats.fromMap(readMap(m['stats'])),
    );
  }
}
