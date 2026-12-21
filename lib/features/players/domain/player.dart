import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';
import 'package:cricket_app/features/players/domain/availability.dart';

export 'package:cricket_app/features/players/domain/availability.dart';

// ---------------------------------------------------------------------------
// Players
// ---------------------------------------------------------------------------

enum PlayingRole { batter, bowler, allRounder, wicketKeeper }

/// How good a player says they are, for matching with similar sides.
enum SkillLevel { beginner, intermediate, advanced }

/// Public profiles show an age group, never a birth date.
enum AgeGroup {
  under14,
  under16,
  under18,
  adult,
  over40;

  /// Under-18 players never appear in player search.
  bool get isMinor => index <= AgeGroup.under18.index;
}

/// Kinds of cricket a player or team plays. Stored by name.
enum CricketFormat { tennisBall, leatherBall, boxCricket, t10, t20, longer }

T? _enumByName<T extends Enum>(List<T> values, Object? name) =>
    name is String ? values.asNameMap()[name] : null;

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
    this.locality = '',
    this.geohash5 = '',
    this.skill,
    this.ageGroup,
    List<CricketFormat>? formats,
    this.discoverable = false,
    Iterable<WeeklySlot>? availability,
    PlayerStats? stats,
  }) : formats = formats ?? [],
       availability = {...?availability},
       stats = stats ?? PlayerStats();

  final String id;
  String name;
  String city;
  PlayingRole role;
  String battingStyle;
  String bowlingStyle;
  String? userId;
  String createdBy;

  // Local cricket finder (Step 14). Added in Step 14; older profiles have none.

  /// Area name, for example "Kothrud".
  String locality;

  /// 5-character geohash of the area (about 5 km), never an exact position.
  String geohash5;
  SkillLevel? skill;
  AgeGroup? ageGroup;
  final List<CricketFormat> formats;

  /// The player chose to appear in player search. Only the person can turn
  /// it on for themselves, and never when under 18 (also checked by rules).
  bool discoverable;

  /// When the player is usually free in a week (Step 15).
  final Set<WeeklySlot> availability;

  final PlayerStats stats;

  /// Whether this player may be shown in player search.
  bool get searchable => discoverable && ageGroup != null && !ageGroup!.isMinor;

  Map<String, dynamic> toMap() => {
    'name': name,
    'nameLower': name.toLowerCase(),
    'city': city,
    'role': role.name,
    'battingStyle': battingStyle,
    'bowlingStyle': bowlingStyle,
    'userId': userId,
    'createdBy': createdBy,
    ...finderMap(),
  };

  /// The finder fields, also saved on their own by the profile screen.
  Map<String, dynamic> finderMap() => {
    'locality': locality,
    'geohash5': geohash5,
    'skill': skill?.name,
    'ageGroup': ageGroup?.name,
    'formats': [for (final f in formats) f.name],
    // Never stored as true unless allowed, so search can trust it.
    'discoverable': searchable,
    'availability': availabilityKeys,
  };

  /// Stored availability, in week order.
  List<String> get availabilityKeys => [
    for (final s in WeeklySlot.parseAll(availability.map((e) => e.key))) s.key,
  ];

  static Player fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) =>
      fromMap(doc.id, doc.data() ?? {});

  static Player fromMap(String id, Map<String, dynamic> m) {
    return Player(
      id: id,
      name: m['name'] as String? ?? '',
      city: m['city'] as String? ?? '',
      role: PlayingRole.values.asNameMap()[m['role']] ?? PlayingRole.batter,
      battingStyle: m['battingStyle'] as String? ?? '',
      bowlingStyle: m['bowlingStyle'] as String? ?? '',
      userId: m['userId'] as String?,
      createdBy: m['createdBy'] as String? ?? '',
      locality: m['locality'] as String? ?? '',
      geohash5: m['geohash5'] as String? ?? '',
      skill: _enumByName(SkillLevel.values, m['skill']),
      ageGroup: _enumByName(AgeGroup.values, m['ageGroup']),
      formats: [
        for (final f in readStrings(m['formats']))
          ?_enumByName(CricketFormat.values, f),
      ],
      discoverable: m['discoverable'] == true,
      availability: WeeklySlot.parseAll(readStrings(m['availability'])),
      stats: PlayerStats.fromMap(readMap(m['stats'])),
    );
  }
}
