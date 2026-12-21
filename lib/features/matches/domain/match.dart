import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';
import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/streaming/domain/video_link.dart';
import 'package:cricket_app/features/teams/domain/team.dart';

// ---------------------------------------------------------------------------
// Matches
// ---------------------------------------------------------------------------

enum MatchStatus { scheduled, live, completed, abandoned }

enum MemberRole { scorer, camera, viewer }

class TeamRef {
  const TeamRef({
    required this.id,
    required this.name,
    required this.shortName,
  });

  final String id;
  final String name;
  final String shortName;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'shortName': shortName,
  };

  static TeamRef fromMap(Map<String, dynamic> m) => TeamRef(
    id: m['id'] as String? ?? '',
    name: m['name'] as String? ?? '',
    shortName: m['shortName'] as String? ?? '',
  );

  static TeamRef of(Team t) =>
      TeamRef(id: t.id, name: t.name, shortName: t.shortName);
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
    this.group,
    this.stage,
    this.koRound,
    this.koSlot,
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
    int? inningsStarted,
    this.revisedOvers,
    this.revisedTarget,
    Map<String, dynamic>? live,
    Map<String, dynamic>? scorecard,
    this.resultText = '',
    this.winnerTeamId,
    this.isTie = false,
    List<InningsSummary>? inningsSummaries,
    Map<String, dynamic>? playerMatchStats,
    this.youtubeUrl = '',
    this.streamStartAt,
    this.sponsorName = '',
    this.sponsorText = '',
    this.sponsorLogoId = '',
    this.statsApplied = false,
    this.isQuick = false,
    MatchRules? rules,
    Map<String, dynamic>? awards,
  }) : inningsStarted = inningsStarted ?? (secondInningsStarted ? 2 : 1),
       rules = rules ?? const MatchRules(),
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

  /// Group-stage name ("A", "B" ...) for a group match, else null.
  final String? group;

  /// "knockout" for knockout matches; null (or "group") for league and group
  /// matches. Added in 1.4.
  final String? stage;

  /// Knockout round (1 = first round, last = final) and position in it.
  final int? koRound;
  final int? koSlot;

  bool get isKnockout => stage == knockoutStage;
  static const knockoutStage = 'knockout';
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

  /// Innings opened by the scorer: 1, 2 after the innings break, 3 and up
  /// for super overs. Matches saved before 1.3 only have
  /// [secondInningsStarted].
  int inningsStarted;

  /// Overs the chasing side gets after a cut (rain, bad light), or null.
  int? revisedOvers;

  /// Target the chasing side must reach after a cut, or null.
  int? revisedTarget;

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

  /// Server time the YouTube stream started (set by the camera phone when it
  /// goes live, or by hand), used to open each ball in the video.
  DateTime? streamStartAt;
  String sponsorName;
  String sponsorText;

  /// Id of the sponsor logo in `logos/` (see LogoRepository), or empty.
  String sponsorLogoId;
  bool statsApplied;

  /// Typed-in teams with no saved team or player profiles.
  final bool isQuick;

  /// Local rules: wide/no-ball runs, last man standing.
  MatchRules rules;

  /// Player of the match etc., set when the match finishes.
  Map<String, dynamic> awards;

  bool get isSetUp =>
      battingFirstTeamId != null && xiA.isNotEmpty && xiB.isNotEmpty;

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
    revisedOvers: revisedOvers,
    revisedTarget: revisedTarget,
  );

  String get title => '${teamA.name} vs ${teamB.name}';

  /// Whether balls can be opened in the video.
  bool get hasVideoLinks =>
      streamStartAt != null && VideoLink.videoId(youtubeUrl) != null;

  /// A YouTube link to [ball] in the match video, or null.
  String? videoLinkFor(Ball ball) {
    final second = videoSecondFor(ball);
    return second == null ? null : VideoLink.linkAt(youtubeUrl, second);
  }

  /// Seconds into the match video where [ball] starts, or null.
  int? videoSecondFor(Ball ball) => hasVideoLinks
      ? VideoLink.secondFor(ballAt: ball.at, streamStartAt: streamStartAt)
      : null;

  Map<String, dynamic> toMap() => {
    'code': code,
    'ownerId': ownerId,
    'teamA': teamA.toMap(),
    'teamB': teamB.toMap(),
    'teamIds': [teamA.id, teamB.id],
    'tournamentId': tournamentId,
    'round': round,
    if (group != null) 'group': group,
    if (stage != null) 'stage': stage,
    if (koRound != null) 'koRound': koRound,
    if (koSlot != null) 'koSlot': koSlot,
    'overs': overs,
    'ballsPerOver': ballsPerOver,
    'playersPerSide': playersPerSide,
    'ground': ground,
    'scheduledAt': scheduledAt == null
        ? null
        : Timestamp.fromDate(scheduledAt!),
    'status': status.name,
    'tossWinnerId': tossWinnerId,
    'tossDecision': tossDecision,
    'battingFirstTeamId': battingFirstTeamId,
    'xiA': xiA,
    'xiB': xiB,
    'playerNames': playerNames,
    'activeScorerUid': activeScorerUid,
    'secondInningsStarted': secondInningsStarted,
    'inningsStarted': inningsStarted,
    'revisedOvers': revisedOvers,
    'revisedTarget': revisedTarget,
    'live': live,
    'scorecard': scorecard,
    'resultText': resultText,
    'winnerTeamId': winnerTeamId,
    'isTie': isTie,
    'inningsSummaries': inningsSummaries.map((e) => e.toMap()).toList(),
    'playerMatchStats': playerMatchStats,
    'youtubeUrl': youtubeUrl,
    if (streamStartAt != null)
      'streamStartAt': Timestamp.fromDate(streamStartAt!),
    'sponsorName': sponsorName,
    'sponsorText': sponsorText,
    'sponsorLogoId': sponsorLogoId,
    'statsApplied': statsApplied,
    'quick': isQuick,
    'rules': rules.toMap(),
    'awards': awards,
  };

  static CricketMatch fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return CricketMatch(
      id: doc.id,
      code: m['code'] as String? ?? '',
      ownerId: m['ownerId'] as String? ?? '',
      teamA: TeamRef.fromMap(readMap(m['teamA'])),
      teamB: TeamRef.fromMap(readMap(m['teamB'])),
      tournamentId: m['tournamentId'] as String?,
      round: (m['round'] as num?)?.toInt(),
      group: m['group'] as String?,
      stage: m['stage'] as String?,
      koRound: (m['koRound'] as num?)?.toInt(),
      koSlot: (m['koSlot'] as num?)?.toInt(),
      overs: readInt(m['overs'], 10),
      ballsPerOver: readInt(m['ballsPerOver'], 6),
      playersPerSide: readInt(m['playersPerSide'], 11),
      ground: m['ground'] as String? ?? '',
      scheduledAt: (m['scheduledAt'] as Timestamp?)?.toDate(),
      status:
          MatchStatus.values.asNameMap()[m['status']] ?? MatchStatus.scheduled,
      tossWinnerId: m['tossWinnerId'] as String?,
      tossDecision: m['tossDecision'] as String?,
      battingFirstTeamId: m['battingFirstTeamId'] as String?,
      xiA: readStrings(m['xiA']),
      xiB: readStrings(m['xiB']),
      playerNames: readMap(m['playerNames'])
          .map((k, v) => MapEntry(k, v as String)),
      activeScorerUid: m['activeScorerUid'] as String?,
      secondInningsStarted: m['secondInningsStarted'] as bool? ?? false,
      inningsStarted: (m['inningsStarted'] as num?)?.toInt(),
      revisedOvers: (m['revisedOvers'] as num?)?.toInt(),
      revisedTarget: (m['revisedTarget'] as num?)?.toInt(),
      live: readMap(m['live']),
      scorecard: readMap(m['scorecard']),
      resultText: m['resultText'] as String? ?? '',
      winnerTeamId: m['winnerTeamId'] as String?,
      isTie: m['isTie'] as bool? ?? false,
      inningsSummaries: ((m['inningsSummaries'] as List?) ?? [])
          .map((e) => InningsSummary.fromMap(readMap(e)))
          .toList(),
      playerMatchStats: readMap(m['playerMatchStats']),
      youtubeUrl: m['youtubeUrl'] as String? ?? '',
      streamStartAt: (m['streamStartAt'] as Timestamp?)?.toDate(),
      sponsorName: m['sponsorName'] as String? ?? '',
      sponsorText: m['sponsorText'] as String? ?? '',
      sponsorLogoId: m['sponsorLogoId'] as String? ?? '',
      statsApplied: m['statsApplied'] as bool? ?? false,
      rules: MatchRules.fromMap(readMap(m['rules'])),
      isQuick: m['quick'] as bool? ?? false,
      awards: readMap(m['awards']),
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
    wideRuns: readInt(m['wideRuns'], 1),
    noBallRuns: readInt(m['noBallRuns'], 1),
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
