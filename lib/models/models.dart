import 'package:cloud_firestore/cloud_firestore.dart';

import '../scoring/engine.dart';
import '../scoring/points_table.dart';

int _int(Object? v, [int fallback = 0]) => (v as num?)?.toInt() ?? fallback;
List<String> _strings(Object? v) =>
    (v as List?)?.map((e) => e as String).toList() ?? <String>[];
Map<String, dynamic> _map(Object? v) =>
    v == null ? <String, dynamic>{} : Map<String, dynamic>.from(v as Map);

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
  String get bestBowling => bestWickets == 0 && bestRuns == 0
      ? '-'
      : '$bestWickets/$bestRuns';

  static PlayerStats fromMap(Map<String, dynamic> m) => PlayerStats()
    ..matches = _int(m['matches'])
    ..innings = _int(m['innings'])
    ..runs = _int(m['runs'])
    ..balls = _int(m['balls'])
    ..fours = _int(m['fours'])
    ..sixes = _int(m['sixes'])
    ..notOuts = _int(m['notOuts'])
    ..highest = _int(m['highest'])
    ..fifties = _int(m['fifties'])
    ..hundreds = _int(m['hundreds'])
    ..ballsBowled = _int(m['ballsBowled'])
    ..runsConceded = _int(m['runsConceded'])
    ..wickets = _int(m['wickets'])
    ..bestWickets = _int(m['bestWickets'])
    ..bestRuns = _int(m['bestRuns']);
}

class Player {
  Player({
    required this.id,
    required this.name,
    this.phone = '',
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
  String phone;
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
    'phone': phone,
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
      phone: m['phone'] as String? ?? '',
      city: m['city'] as String? ?? '',
      role: PlayingRole.values.asNameMap()[m['role']] ?? PlayingRole.batter,
      battingStyle: m['battingStyle'] as String? ?? '',
      bowlingStyle: m['bowlingStyle'] as String? ?? '',
      userId: m['userId'] as String?,
      createdBy: m['createdBy'] as String? ?? '',
      stats: PlayerStats.fromMap(_map(m['stats'])),
    );
  }
}

// ---------------------------------------------------------------------------
// Teams
// ---------------------------------------------------------------------------

class Team {
  Team({
    required this.id,
    required this.name,
    required this.shortName,
    this.city = '',
    required this.ownerId,
    List<String>? playerIds,
    this.captainId,
    this.viceCaptainId,
    this.keeperId,
    this.colorValue = 0xFF1E6F3E,
  }) : playerIds = playerIds ?? [];

  final String id;
  String name;
  String shortName;
  String city;
  final String ownerId;
  final List<String> playerIds;
  String? captainId;
  String? viceCaptainId;
  String? keeperId;
  int colorValue;

  Map<String, dynamic> toMap() => {
    'name': name,
    'nameLower': name.toLowerCase(),
    'shortName': shortName,
    'city': city,
    'ownerId': ownerId,
    'playerIds': playerIds,
    'captainId': captainId,
    'viceCaptainId': viceCaptainId,
    'keeperId': keeperId,
    'colorValue': colorValue,
  };

  static Team fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Team(
      id: doc.id,
      name: m['name'] as String? ?? '',
      shortName: m['shortName'] as String? ?? '',
      city: m['city'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      playerIds: _strings(m['playerIds']),
      captainId: m['captainId'] as String?,
      viceCaptainId: m['viceCaptainId'] as String?,
      keeperId: m['keeperId'] as String?,
      colorValue: _int(m['colorValue'], 0xFF1E6F3E),
    );
  }
}

// ---------------------------------------------------------------------------
// Tournaments
// ---------------------------------------------------------------------------

class Tournament {
  Tournament({
    required this.id,
    required this.name,
    this.city = '',
    required this.ownerId,
    List<String>? teamIds,
    this.overs = 10,
    this.playersPerSide = 11,
    this.startDate,
    this.sponsorName = '',
    this.sponsorText = '',
    this.sponsorLogo = '',
  }) : teamIds = teamIds ?? [];

  final String id;
  String name;
  String city;
  final String ownerId;
  final List<String> teamIds;
  int overs;
  int playersPerSide;
  DateTime? startDate;
  String sponsorName;
  String sponsorText;
  String sponsorLogo;

  Map<String, dynamic> toMap() => {
    'name': name,
    'city': city,
    'ownerId': ownerId,
    'teamIds': teamIds,
    'overs': overs,
    'playersPerSide': playersPerSide,
    'startDate': startDate == null ? null : Timestamp.fromDate(startDate!),
    'sponsorName': sponsorName,
    'sponsorText': sponsorText,
    'sponsorLogo': sponsorLogo,
  };

  static Tournament fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Tournament(
      id: doc.id,
      name: m['name'] as String? ?? '',
      city: m['city'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      teamIds: _strings(m['teamIds']),
      overs: _int(m['overs'], 10),
      playersPerSide: _int(m['playersPerSide'], 11),
      startDate: (m['startDate'] as Timestamp?)?.toDate(),
      sponsorName: m['sponsorName'] as String? ?? '',
      sponsorText: m['sponsorText'] as String? ?? '',
      sponsorLogo: m['sponsorLogo'] as String? ?? '',
    );
  }
}

// ---------------------------------------------------------------------------
// Matches
// ---------------------------------------------------------------------------

enum MatchStatus { scheduled, live, completed, abandoned }

enum MemberRole { scorer, camera, viewer }

class TeamRef {
  const TeamRef({required this.id, required this.name, required this.shortName});

  final String id;
  final String name;
  final String shortName;

  Map<String, dynamic> toMap() => {'id': id, 'name': name, 'shortName': shortName};

  static TeamRef fromMap(Map<String, dynamic> m) => TeamRef(
    id: m['id'] as String? ?? '',
    name: m['name'] as String? ?? '',
    shortName: m['shortName'] as String? ?? '',
  );

  static TeamRef of(Team t) => TeamRef(id: t.id, name: t.name, shortName: t.shortName);
}

class CricketMatch {
  CricketMatch({
    required this.id,
    required this.code,
    required this.ownerId,
    required this.teamA,
    required this.teamB,
    this.tournamentId,
    this.round,
    this.overs = 10,
    this.ballsPerOver = 6,
    this.playersPerSide = 11,
    this.ground = '',
    this.scheduledAt,
    this.status = MatchStatus.scheduled,
    this.tossWinnerId,
    this.tossDecision,
    this.battingFirstTeamId,
    List<String>? xiA,
    List<String>? xiB,
    Map<String, String>? playerNames,
    this.activeScorerUid,
    this.secondInningsStarted = false,
    Map<String, dynamic>? live,
    Map<String, dynamic>? scorecard,
    this.resultText = '',
    this.winnerTeamId,
    this.isTie = false,
    List<InningsSummary>? inningsSummaries,
    Map<String, dynamic>? playerMatchStats,
    this.youtubeUrl = '',
    this.sponsorName = '',
    this.sponsorText = '',
    this.sponsorLogo = '',
    this.statsApplied = false,
    MatchRules? rules,
    Map<String, dynamic>? awards,
  }) : rules = rules ?? const MatchRules(),
       awards = awards ?? {},
       xiA = xiA ?? [],
       xiB = xiB ?? [],
       playerNames = playerNames ?? {},
       live = live ?? {},
       scorecard = scorecard ?? {},
       inningsSummaries = inningsSummaries ?? [],
       playerMatchStats = playerMatchStats ?? {};

  final String id;
  final String code;
  final String ownerId;
  final TeamRef teamA;
  final TeamRef teamB;
  final String? tournamentId;
  final int? round;
  int overs;
  int ballsPerOver;
  int playersPerSide;
  String ground;
  DateTime? scheduledAt;
  MatchStatus status;
  String? tossWinnerId;
  String? tossDecision;
  String? battingFirstTeamId;
  List<String> xiA;
  List<String> xiB;
  Map<String, String> playerNames;
  String? activeScorerUid;
  bool secondInningsStarted;

  /// Small live summary (score, batters, bowler, last balls) for score bars.
  Map<String, dynamic> live;

  /// Full scorecard snapshot for viewers and the web page.
  Map<String, dynamic> scorecard;
  String resultText;
  String? winnerTeamId;
  bool isTie;
  List<InningsSummary> inningsSummaries;

  /// Per-player figures from this match, used for tournament leaderboards.
  Map<String, dynamic> playerMatchStats;
  String youtubeUrl;
  String sponsorName;
  String sponsorText;

  /// Small sponsor logo as base64 PNG (kept under ~60 KB).
  String sponsorLogo;
  bool statsApplied;

  /// Local rules: wide/no-ball runs, last man standing.
  MatchRules rules;

  /// Player of the match etc., set when the match finishes.
  Map<String, dynamic> awards;

  bool get isSetUp => battingFirstTeamId != null && xiA.isNotEmpty && xiB.isNotEmpty;

  TeamRef team(String id) => id == teamA.id ? teamA : teamB;

  List<String> xiOf(String teamId) => teamId == teamA.id ? xiA : xiB;

  String nameOf(String playerId) => playerNames[playerId] ?? 'Player';

  MatchConfig get config => MatchConfig(
    teamAId: teamA.id,
    teamBId: teamB.id,
    battingFirstTeamId: battingFirstTeamId ?? teamA.id,
    overs: overs,
    ballsPerOver: ballsPerOver,
    playersPerSide: playersPerSide,
    lastManStanding: rules.lastManStanding,
  );

  String get title => '${teamA.name} vs ${teamB.name}';

  Map<String, dynamic> toMap() => {
    'code': code,
    'ownerId': ownerId,
    'teamA': teamA.toMap(),
    'teamB': teamB.toMap(),
    'teamIds': [teamA.id, teamB.id],
    'tournamentId': tournamentId,
    'round': round,
    'overs': overs,
    'ballsPerOver': ballsPerOver,
    'playersPerSide': playersPerSide,
    'ground': ground,
    'scheduledAt': scheduledAt == null ? null : Timestamp.fromDate(scheduledAt!),
    'status': status.name,
    'tossWinnerId': tossWinnerId,
    'tossDecision': tossDecision,
    'battingFirstTeamId': battingFirstTeamId,
    'xiA': xiA,
    'xiB': xiB,
    'playerNames': playerNames,
    'activeScorerUid': activeScorerUid,
    'secondInningsStarted': secondInningsStarted,
    'live': live,
    'scorecard': scorecard,
    'resultText': resultText,
    'winnerTeamId': winnerTeamId,
    'isTie': isTie,
    'inningsSummaries': inningsSummaries.map((e) => e.toMap()).toList(),
    'playerMatchStats': playerMatchStats,
    'youtubeUrl': youtubeUrl,
    'sponsorName': sponsorName,
    'sponsorText': sponsorText,
    'sponsorLogo': sponsorLogo,
    'statsApplied': statsApplied,
    'rules': rules.toMap(),
    'awards': awards,
  };

  static CricketMatch fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return CricketMatch(
      id: doc.id,
      code: m['code'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      teamA: TeamRef.fromMap(_map(m['teamA'])),
      teamB: TeamRef.fromMap(_map(m['teamB'])),
      tournamentId: m['tournamentId'] as String?,
      round: (m['round'] as num?)?.toInt(),
      overs: _int(m['overs'], 10),
      ballsPerOver: _int(m['ballsPerOver'], 6),
      playersPerSide: _int(m['playersPerSide'], 11),
      ground: m['ground'] as String? ?? '',
      scheduledAt: (m['scheduledAt'] as Timestamp?)?.toDate(),
      status: MatchStatus.values.asNameMap()[m['status']] ?? MatchStatus.scheduled,
      tossWinnerId: m['tossWinnerId'] as String?,
      tossDecision: m['tossDecision'] as String?,
      battingFirstTeamId: m['battingFirstTeamId'] as String?,
      xiA: _strings(m['xiA']),
      xiB: _strings(m['xiB']),
      playerNames: _map(m['playerNames']).map((k, v) => MapEntry(k, v as String)),
      activeScorerUid: m['activeScorerUid'] as String?,
      secondInningsStarted: m['secondInningsStarted'] as bool? ?? false,
      live: _map(m['live']),
      scorecard: _map(m['scorecard']),
      resultText: m['resultText'] as String? ?? '',
      winnerTeamId: m['winnerTeamId'] as String?,
      isTie: m['isTie'] as bool? ?? false,
      inningsSummaries: ((m['inningsSummaries'] as List?) ?? [])
          .map((e) => InningsSummary.fromMap(_map(e)))
          .toList(),
      playerMatchStats: _map(m['playerMatchStats']),
      youtubeUrl: m['youtubeUrl'] as String? ?? '',
      sponsorName: m['sponsorName'] as String? ?? '',
      sponsorText: m['sponsorText'] as String? ?? '',
      sponsorLogo: m['sponsorLogo'] as String? ?? '',
      statsApplied: m['statsApplied'] as bool? ?? false,
      rules: MatchRules.fromMap(_map(m['rules'])),
      awards: _map(m['awards']),
    );
  }
}

/// Local rules chosen before the toss.
class MatchRules {
  const MatchRules({
    this.wideRuns = 1,
    this.noBallRuns = 1,
    this.wideCountsAsBall = false,
    this.noBallCountsAsBall = false,
    this.lastManStanding = false,
  });

  /// Runs added for a wide (0, 1 or 2).
  final int wideRuns;

  /// Runs added for a no-ball (0, 1 or 2).
  final int noBallRuns;

  /// The wide is not bowled again.
  final bool wideCountsAsBall;

  /// The no-ball is not bowled again.
  final bool noBallCountsAsBall;

  /// The last batter can carry on alone.
  final bool lastManStanding;

  bool get isStandard =>
      wideRuns == 1 &&
      noBallRuns == 1 &&
      !wideCountsAsBall &&
      !noBallCountsAsBall &&
      !lastManStanding;

  MatchRules copyWith({
    int? wideRuns,
    int? noBallRuns,
    bool? wideCountsAsBall,
    bool? noBallCountsAsBall,
    bool? lastManStanding,
  }) => MatchRules(
    wideRuns: wideRuns ?? this.wideRuns,
    noBallRuns: noBallRuns ?? this.noBallRuns,
    wideCountsAsBall: wideCountsAsBall ?? this.wideCountsAsBall,
    noBallCountsAsBall: noBallCountsAsBall ?? this.noBallCountsAsBall,
    lastManStanding: lastManStanding ?? this.lastManStanding,
  );

  Map<String, dynamic> toMap() => {
    'wideRuns': wideRuns,
    'noBallRuns': noBallRuns,
    'wideCountsAsBall': wideCountsAsBall,
    'noBallCountsAsBall': noBallCountsAsBall,
    'lastManStanding': lastManStanding,
  };

  static MatchRules fromMap(Map<String, dynamic> m) => MatchRules(
    wideRuns: _int(m['wideRuns'], 1),
    noBallRuns: _int(m['noBallRuns'], 1),
    wideCountsAsBall: m['wideCountsAsBall'] as bool? ?? false,
    noBallCountsAsBall: m['noBallCountsAsBall'] as bool? ?? false,
    lastManStanding: m['lastManStanding'] as bool? ?? false,
  );
}

class MatchMember {
  const MatchMember({
    required this.uid,
    required this.name,
    required this.role,
    required this.approved,
  });

  final String uid;
  final String name;
  final MemberRole role;
  final bool approved;

  static MatchMember fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return MatchMember(
      uid: doc.id,
      name: m['name'] as String? ?? '',
      role: MemberRole.values.asNameMap()[m['role']] ?? MemberRole.viewer,
      approved: m['approved'] as bool? ?? false,
    );
  }
}
