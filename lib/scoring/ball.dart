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
}

extension WicketKindInfo on WicketKind {
  /// Whether the bowler gets credit for this wicket.
  bool get creditsBowler => switch (this) {
    WicketKind.runOut || WicketKind.retiredOut => false,
    _ => true,
  };

  String get label => switch (this) {
    WicketKind.bowled => 'Bowled',
    WicketKind.caught => 'Caught',
    WicketKind.lbw => 'LBW',
    WicketKind.stumped => 'Stumped',
    WicketKind.hitWicket => 'Hit wicket',
    WicketKind.runOut => 'Run out',
    WicketKind.retiredOut => 'Retired out',
  };
}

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

  bool get isLegal => extra != ExtraType.wide && extra != ExtraType.noBall;

  int get penaltyRuns =>
      extra == ExtraType.wide || extra == ExtraType.noBall ? 1 : 0;

  /// Everything added to the team total by this ball.
  int get totalRuns => batRuns + extraRuns + penaltyRuns;

  /// Runs charged to the bowler. Byes and leg byes are not the bowler's fault.
  int get bowlerRuns => switch (extra) {
    ExtraType.none => batRuns,
    ExtraType.wide => 1 + extraRuns,
    ExtraType.noBall => 1 + batRuns,
    ExtraType.bye || ExtraType.legBye => 0,
  };

  /// Runs the batters actually ran (decides who faces the next ball).
  int get runsRan => batRuns + extraRuns;

  /// Whether the striker faced this ball (wides do not count as faced).
  bool get facedByStriker => extra != ExtraType.wide;

  /// Short label shown in "this over", e.g. 4, W, Wd, 2Nb, 1Lb.
  String get label {
    final w = wicket != null ? 'W' : '';
    switch (extra) {
      case ExtraType.none:
        if (wicket != null) return batRuns > 0 ? '${batRuns}W' : 'W';
        return batRuns == 0 ? '•' : '$batRuns';
      case ExtraType.wide:
        return '${extraRuns > 0 ? 1 + extraRuns : ''}Wd$w';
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
  );
}
