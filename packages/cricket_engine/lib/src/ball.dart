import 'dart:math' as math;

/// One delivery (or one extra) recorded by the scorer.
///
/// Balls are stored in Firestore under matches/{matchId}/balls/{seq}, where
/// the document id is the zero-padded running number. Because a ball document
/// can only be created once, two phones can never record the same ball twice.
enum ExtraType { none, wide, noBall, bye, legBye }

enum WicketKind {
  bowled,
  caught,
  lbw,
  stumped,
  hitWicket,
  runOut,
  retiredOut,
  retiredHurt,
}

/// Fielder id used for a substitute fielder who is not in the playing XI.
const substituteFielderId = '__sub__';

extension WicketKindInfo on WicketKind {
  /// Whether the bowler gets credit for this wicket.
  bool get creditsBowler => switch (this) {
    WicketKind.runOut ||
    WicketKind.retiredOut ||
    WicketKind.retiredHurt => false,
    _ => true,
  };

  /// Retired hurt is not a wicket: the batter may come back later.
  bool get countsAsWicket => this != WicketKind.retiredHurt;

  /// Retirements happen between balls, not on a delivery.
  bool get isRetirement =>
      this == WicketKind.retiredHurt || this == WicketKind.retiredOut;

  String get label => switch (this) {
    WicketKind.bowled => 'Bowled',
    WicketKind.caught => 'Caught',
    WicketKind.lbw => 'LBW',
    WicketKind.stumped => 'Stumped',
    WicketKind.hitWicket => 'Hit wicket',
    WicketKind.runOut => 'Run out',
    WicketKind.retiredOut => 'Retired out',
    WicketKind.retiredHurt => 'Retired hurt',
  };
}

/// Number of wagon wheel zones a shot can go to.
const shotZoneCount = 8;

/// The eight wagon wheel zones, numbered clockwise from straight down the
/// ground, as seen from behind the wicketkeeper (bowler at the top).
///
/// The zone is where the ball went on the field, so it is the same for left
/// and right handers. The names are the fielding positions for a
/// right-handed batter; for a left hander, off and leg side swap.
abstract final class ShotZones {
  /// English names, index 0 is zone 1.
  static const names = [
    'Long off',
    'Cover',
    'Point',
    'Third man',
    'Fine leg',
    'Square leg',
    'Mid wicket',
    'Long on',
  ];

  /// Name of [zone] (1 to 8), or '' if it is not a valid zone.
  static String name(int? zone) => isValid(zone) ? names[zone! - 1] : '';

  static bool isValid(int? zone) =>
      zone != null && zone >= 1 && zone <= shotZoneCount;

  /// Reads a stored zone, ignoring anything out of range.
  static int? parse(Object? value) {
    final zone = value is num ? value.toInt() : null;
    return isValid(zone) ? zone : null;
  }

  /// Zone for a tap at [dx], [dy] from the batter's crease, with y pointing
  /// down the screen (towards the keeper). Straight down the ground (up on
  /// screen) is the border of zones 8 and 1.
  static int fromOffset(double dx, double dy) {
    // Angle clockwise from "up" in degrees, 0 to 360.
    var degrees = _atan2Degrees(dx, -dy);
    if (degrees < 0) degrees += 360;
    final zone = (degrees ~/ (360 / shotZoneCount)) + 1;
    return zone > shotZoneCount ? shotZoneCount : zone;
  }
}

double _atan2Degrees(double x, double y) => math.atan2(x, y) * 180 / math.pi;

class Wicket {
  const Wicket({required this.kind, required this.playerOutId, this.fielderId});

  final WicketKind kind;
  final String playerOutId;
  final String? fielderId;

  Map<String, dynamic> toMap() => {
    'kind': kind.name,
    'playerOutId': playerOutId,
    if (fielderId != null) 'fielderId': fielderId,
  };

  static Wicket fromMap(Map<String, dynamic> map) => Wicket(
    kind: WicketKind.values.byName(map['kind'] as String),
    playerOutId: map['playerOutId'] as String,
    fielderId: map['fielderId'] as String?,
  );
}

class Ball {
  const Ball({
    required this.seq,
    required this.innings,
    required this.strikerId,
    required this.nonStrikerId,
    required this.bowlerId,
    this.batRuns = 0,
    this.extra = ExtraType.none,
    this.extraRuns = 0,
    this.wicket,
    this.scorerUid,
    this.penalty,
    this.countsAsBall = false,
    this.isEvent = false,
    this.shotZone,
    this.at,
  });

  /// Running number across the whole match, starting at 1.
  final int seq;

  /// 0 for the first innings, 1 for the second.
  final int innings;
  final String strikerId;
  final String nonStrikerId;
  final String bowlerId;

  /// Runs scored off the bat.
  final int batRuns;
  final ExtraType extra;

  /// Extra runs on top of the automatic 1 for a wide or no-ball, or the
  /// number of byes / leg byes.
  final int extraRuns;
  final Wicket? wicket;
  final String? scorerUid;

  /// Runs given for a wide or no-ball under this match's local rules
  /// (normally 1). Saved on each ball so later rule changes don't rewrite it.
  final int? penalty;

  /// Local rule: the wide or no-ball still counts as one of the over's balls.
  final bool countsAsBall;

  /// Not a delivery: a batter retiring between balls. Carries [wicket].
  final bool isEvent;

  /// Where the shot went, for the wagon wheel: 1 to [shotZoneCount], or null
  /// when the scorer skipped it. See [ShotZones] for the zone names.
  final int? shotZone;

  /// When the ball was recorded (server time), or null for a ball that is
  /// not saved yet. Used to find the ball in the match video. Not part of
  /// [toMap]: the repository writes it.
  final DateTime? at;

  bool get _isWideOrNoBall =>
      extra == ExtraType.wide || extra == ExtraType.noBall;

  bool get isLegal => !isEvent && (!_isWideOrNoBall || countsAsBall);

  int get penaltyRuns => _isWideOrNoBall ? (penalty ?? 1) : 0;

  /// Everything added to the team total by this ball.
  int get totalRuns => batRuns + extraRuns + penaltyRuns;

  /// Runs charged to the bowler. Byes and leg byes are not the bowler's fault.
  int get bowlerRuns => switch (extra) {
    ExtraType.none => batRuns,
    ExtraType.wide => penaltyRuns + extraRuns,
    ExtraType.noBall => penaltyRuns + batRuns,
    ExtraType.bye || ExtraType.legBye => 0,
  };

  /// Runs the batters actually ran (decides who faces the next ball).
  int get runsRan => batRuns + extraRuns;

  /// Whether the striker faced this ball (wides do not count as faced).
  bool get facedByStriker => extra != ExtraType.wide;

  /// Short label shown in "this over", e.g. 4, W, Wd, 2Nb, 1Lb.
  String get label {
    if (isEvent) {
      return wicket?.kind == WicketKind.retiredHurt ? 'RH' : 'RO';
    }
    final w = wicket != null ? 'W' : '';
    switch (extra) {
      case ExtraType.none:
        if (wicket != null) return batRuns > 0 ? '${batRuns}W' : 'W';
        return batRuns == 0 ? '•' : '$batRuns';
      case ExtraType.wide:
        final total = penaltyRuns + extraRuns;
        return '${total != 1 ? total : ''}Wd$w';
      case ExtraType.noBall:
        final runs = batRuns + extraRuns;
        return '${runs > 0 ? runs : ''}Nb$w';
      case ExtraType.bye:
        return '${extraRuns}B$w';
      case ExtraType.legBye:
        return '${extraRuns}Lb$w';
    }
  }

  String get docId => seq.toString().padLeft(5, '0');

  Map<String, dynamic> toMap() => {
    'seq': seq,
    'innings': innings,
    'strikerId': strikerId,
    'nonStrikerId': nonStrikerId,
    'bowlerId': bowlerId,
    'batRuns': batRuns,
    'extra': extra.name,
    'extraRuns': extraRuns,
    if (wicket != null) 'wicket': wicket!.toMap(),
    if (scorerUid != null) 'scorerUid': scorerUid,
    if (penalty != null) 'penalty': penalty,
    if (countsAsBall) 'countsAsBall': true,
    if (isEvent) 'event': 'retire',
    if (shotZone != null) 'shotZone': shotZone,
  };

  static Ball fromMap(Map<String, dynamic> map) => Ball(
    seq: (map['seq'] as num).toInt(),
    innings: (map['innings'] as num).toInt(),
    strikerId: map['strikerId'] as String,
    nonStrikerId: map['nonStrikerId'] as String,
    bowlerId: map['bowlerId'] as String,
    batRuns: (map['batRuns'] as num?)?.toInt() ?? 0,
    extra: ExtraType.values.byName(map['extra'] as String? ?? 'none'),
    extraRuns: (map['extraRuns'] as num?)?.toInt() ?? 0,
    wicket: map['wicket'] == null
        ? null
        : Wicket.fromMap(Map<String, dynamic>.from(map['wicket'] as Map)),
    scorerUid: map['scorerUid'] as String?,
    penalty: (map['penalty'] as num?)?.toInt(),
    countsAsBall: map['countsAsBall'] as bool? ?? false,
    isEvent: map['event'] != null,
    shotZone: ShotZones.parse(map['shotZone']),
    at: _readTime(map['at']),
  );

  /// Reads `at` given as a [DateTime] or milliseconds since 1970. The app
  /// turns Firestore timestamps into a [DateTime] before calling [fromMap].
  static DateTime? _readTime(Object? value) => switch (value) {
    DateTime t => t,
    num ms => DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true),
    _ => null,
  };

  /// A copy with some fields changed (used when the scorer edits a ball).
  Ball copyWith({
    String? strikerId,
    String? nonStrikerId,
    String? bowlerId,
    int? batRuns,
    ExtraType? extra,
    int? extraRuns,
    Wicket? wicket,
    bool clearWicket = false,
    String? scorerUid,
    int? penalty,
    bool? countsAsBall,
    int? shotZone,
    bool clearShotZone = false,
  }) => Ball(
    seq: seq,
    innings: innings,
    strikerId: strikerId ?? this.strikerId,
    nonStrikerId: nonStrikerId ?? this.nonStrikerId,
    bowlerId: bowlerId ?? this.bowlerId,
    batRuns: batRuns ?? this.batRuns,
    extra: extra ?? this.extra,
    extraRuns: extraRuns ?? this.extraRuns,
    wicket: clearWicket ? null : (wicket ?? this.wicket),
    scorerUid: scorerUid ?? this.scorerUid,
    penalty: penalty ?? this.penalty,
    countsAsBall: countsAsBall ?? this.countsAsBall,
    isEvent: isEvent,
    shotZone: clearShotZone ? null : (shotZone ?? this.shotZone),
    at: at,
  );
}
