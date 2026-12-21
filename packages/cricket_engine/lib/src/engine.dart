import 'ball.dart';
import 'commentary.dart';

/// Pure scoring logic. It replays the list of balls and works out the score,
/// every batter's and bowler's figures, who is on strike, and the result.
/// It has no Firebase or Flutter code, so it is fully unit tested.

String oversText(int legalBalls, int ballsPerOver) =>
    '${legalBalls ~/ ballsPerOver}.${legalBalls % ballsPerOver}';

class BatterLine {
  BatterLine(this.playerId);

  final String playerId;
  int runs = 0;
  int balls = 0;
  int fours = 0;
  int sixes = 0;
  bool isOut = false;

  /// Retired hurt and not (yet) back at the crease.
  bool retired = false;
  String dismissal = 'not out';

  double get strikeRate => balls == 0 ? 0 : runs * 100 / balls;
}

class BowlerLine {
  BowlerLine(this.playerId);

  final String playerId;
  int legalBalls = 0;
  int runs = 0;
  int wickets = 0;
  int maidens = 0;
  int wides = 0;
  int noBalls = 0;

  double economy(int ballsPerOver) =>
      legalBalls == 0 ? 0 : runs * ballsPerOver / legalBalls;
}

class FallOfWicket {
  const FallOfWicket(this.runs, this.wicketNumber, this.playerId, this.overs);

  final int runs;
  final int wicketNumber;
  final String playerId;
  final String overs;
}

class InningsState {
  InningsState({
    required this.index,
    required this.battingTeamId,
    required this.bowlingTeamId,
  });

  final int index;
  final String battingTeamId;
  final String bowlingTeamId;

  int runs = 0;
  int wickets = 0;
  int legalBalls = 0;
  int wides = 0;
  int noBalls = 0;
  int byes = 0;
  int legByes = 0;

  /// Batters in the order they came in.
  final Map<String, BatterLine> batters = {};

  /// Bowlers in the order they first bowled.
  final Map<String, BowlerLine> bowlers = {};
  final List<FallOfWicket> fallOfWickets = [];

  /// Catches, stumpings and run outs by fielder id (for awards).
  final Map<String, int> catches = {};
  final Map<String, int> stumpings = {};
  final Map<String, int> runOuts = {};

  /// Last man standing: one batter left, batting without a partner.
  bool solo = false;

  /// Labels of the balls in the current (or just finished) over.
  final List<String> thisOver = [];

  /// Who faces the next ball. Null when a new batter must be chosen.
  String? striker;
  String? nonStriker;

  /// Bowler of the last ball bowled.
  String? currentBowler;

  /// True when an over has just ended and a new bowler must be picked.
  bool needsNewBowler = true;

  /// Bowler of the over that just finished (cannot bowl the next one).
  String? previousOverBowler;

  /// Runs charged to the bowler in the current over (for maidens).
  int overBowlerRuns = 0;

  int partnershipRuns = 0;
  int partnershipBalls = 0;
  bool isComplete = false;

  int get extras => wides + noBalls + byes + legByes;

  int get ballCount => legalBalls;

  BatterLine batter(String id) => batters.putIfAbsent(id, () => BatterLine(id));

  BowlerLine bowler(String id) => bowlers.putIfAbsent(id, () => BowlerLine(id));
}

class MatchConfig {
  const MatchConfig({
    required this.teamAId,
    required this.teamBId,
    required this.battingFirstTeamId,
    required this.overs,
    this.ballsPerOver = 6,
    this.playersPerSide = 11,
    this.lastManStanding = false,
    this.revisedOvers,
    this.revisedTarget,
  });

  final String teamAId;
  final String teamBId;
  final String battingFirstTeamId;
  final int overs;
  final int ballsPerOver;
  final int playersPerSide;

  /// Local rule: the last batter can bat alone, so all players must be out.
  final bool lastManStanding;

  /// Overs the chasing side gets after a rain or time cut (null = [overs]).
  final int? revisedOvers;

  /// Target the chasing side must reach after a cut (null = 1st innings + 1).
  final int? revisedTarget;

  /// Whether the chase was cut short or given a different target.
  bool get isRevised => revisedOvers != null || revisedTarget != null;

  /// Super overs are one over each with two wickets (three batters).
  static const superOverWickets = 2;

  String get battingSecondTeamId =>
      battingFirstTeamId == teamAId ? teamBId : teamAId;

  int get maxLegalBalls => overs * ballsPerOver;

  /// An innings ends when this many wickets fall (last batter has no
  /// partner, unless last man standing is on).
  int get maxWickets => lastManStanding ? playersPerSide : playersPerSide - 1;

  /// Whether innings [index] is a super over (innings 2 and up).
  static bool isSuperOver(int index) => index >= 2;

  /// Super over number for innings [index] (1 for innings 2 and 3), or 0.
  static int superOverNumber(int index) =>
      isSuperOver(index) ? (index - 2) ~/ 2 + 1 : 0;

  /// Overs allowed in innings [index].
  int oversFor(int index) => switch (index) {
    0 => overs,
    1 => revisedOvers ?? overs,
    _ => 1,
  };

  /// Legal balls allowed in innings [index].
  int quotaBalls(int index) => oversFor(index) * ballsPerOver;

  /// Wickets that end innings [index].
  int maxWicketsFor(int index) => isSuperOver(index)
      ? (maxWickets < superOverWickets ? maxWickets : superOverWickets)
      : maxWickets;
}

class MatchResult {
  const MatchResult({
    this.winnerTeamId,
    required this.isTie,
    required this.margin,
    this.superOvers = 0,
    this.revised = false,
  });

  final String? winnerTeamId;
  final bool isTie;

  /// e.g. "12 runs" or "4 wickets". Empty for a tie or a super over win.
  final String margin;

  /// Super overs played. When above 0, the main match was a tie and the
  /// result comes from the last super over ([isTie] if that was tied too).
  final int superOvers;

  /// The main result used a revised target (shortened chase).
  final bool revised;
}

class MatchState {
  MatchState(this.config);

  final MatchConfig config;
  final List<InningsState> innings = [];
  int lastSeq = 0;
  MatchResult? result;

  /// Automatic commentary, one line per ball or retirement, oldest first.
  final List<CommentaryLine> commentary = [];

  /// The balls this state was replayed from, in order (for charts and
  /// partnerships, see `InningsCharts`).
  List<Ball> balls = const [];

  InningsState? get current => innings.isEmpty ? null : innings.last;

  /// Runs the side batting in innings [index] must reach to win, or null
  /// for an innings that sets a target (0, 2, 4 ...).
  int? targetFor(int index) {
    if (index.isEven || index >= innings.length + 1) return null;
    if (index == 1) return config.revisedTarget ?? innings[0].runs + 1;
    return innings[index - 1].runs + 1;
  }

  /// Runs needed to win in the current chase, or null when setting a target.
  int? get target => current == null ? null : targetFor(current!.index);

  /// Target to show while waiting to start the next innings.
  int? get nextTarget {
    final c = current;
    if (c == null || c.index.isOdd) return null;
    return c.index == 0 ? (config.revisedTarget ?? c.runs + 1) : c.runs + 1;
  }

  bool get isComplete => result != null;

  /// The current innings is over and the next one (2nd innings or the
  /// second half of a super over) has not started.
  bool get awaitingNextInnings {
    final c = current;
    return c != null && c.isComplete && innings.length.isOdd && result == null;
  }

  /// Whether the scorer should start the 2nd innings.
  bool get awaitingSecondInnings => awaitingNextInnings && innings.length == 1;

  /// The match (or the last super over) is tied, so a super over can follow.
  bool get canStartSuperOver => result?.isTie == true;

  /// Super overs started so far.
  int get superOvers => ScoringEngine._superOversIn(innings.length);

  /// Overs allowed in the current innings.
  int get currentOvers => config.oversFor(current?.index ?? 0);

  int? get runsNeeded {
    final t = target;
    if (t == null) return null;
    return t - current!.runs;
  }

  int? get ballsRemaining {
    final c = current;
    if (c == null) return null;
    return config.quotaBalls(c.index) - c.legalBalls;
  }

  double get currentRunRate {
    final c = current;
    if (c == null || c.legalBalls == 0) return 0;
    return c.runs * config.ballsPerOver / c.legalBalls;
  }

  double? get requiredRunRate {
    final need = runsNeeded;
    final left = ballsRemaining;
    if (need == null || left == null || left <= 0) return null;
    return need * config.ballsPerOver / left;
  }
}

class ScoringEngine {
  /// Rebuilds the full match state from the balls recorded so far.
  ///
  /// [inningsStarted] is how many innings the scorer has opened, so the next
  /// innings exists before its first ball and openers can be picked: 2 after
  /// "Start 2nd innings", 3 or more once a super over starts.
  /// [secondInningsStarted] is the older flag for `inningsStarted: 2`.
  /// A super over is only opened when the match before it is tied.
  static MatchState replay(
    MatchConfig config,
    List<Ball> balls, {
    bool secondInningsStarted = false,
    int inningsStarted = 1,
  }) {
    final state = MatchState(config);
    final sorted = [...balls]..sort((a, b) => a.seq.compareTo(b.seq));
    state.balls = List.unmodifiable(sorted);

    _startInnings(state);
    final writer = CommentaryWriter(state);

    for (final ball in sorted) {
      while (ball.innings >= state.innings.length) {
        state.innings.last.isComplete = true;
        _startInnings(state);
      }
      final inn = state.innings[ball.innings];
      final wasComplete = inn.isComplete;
      _apply(state, inn, ball);
      writer.write(inn, ball, wasComplete: wasComplete);
      state.lastSeq = ball.seq;
    }

    var started = inningsStarted;
    if (secondInningsStarted && started < 2) started = 2;
    while (state.innings.length < started) {
      final next = state.innings.length;
      if (next >= 2 && next.isEven) {
        _checkCompletion(state);
        if (!state.canStartSuperOver) break;
        state.result = null;
      }
      state.innings.last.isComplete = true;
      _startInnings(state);
    }

    _checkCompletion(state);
    return state;
  }

  static int _superOversIn(int inningsCount) =>
      inningsCount <= 2 ? 0 : (inningsCount - 1) ~/ 2;

  /// Adds the next innings. Innings 1 is the chase; from innings 2 on,
  /// super overs come in pairs and the side that batted second in the pair
  /// before bats first.
  static void _startInnings(MatchState state) {
    final config = state.config;
    final index = state.innings.length;
    final String batting;
    if (index == 0) {
      batting = config.battingFirstTeamId;
    } else if (index == 1) {
      batting = config.battingSecondTeamId;
    } else if (index.isEven) {
      batting = state.innings[index - 1].battingTeamId;
    } else {
      batting = state.innings[index - 1].bowlingTeamId;
    }
    state.innings.add(
      InningsState(
        index: index,
        battingTeamId: batting,
        bowlingTeamId: batting == config.teamAId
            ? config.teamBId
            : config.teamAId,
      ),
    );
  }

  static void _apply(MatchState state, InningsState inn, Ball ball) {
    final config = state.config;

    if (ball.isEvent) {
      _applyRetirement(state, inn, ball);
      return;
    }

    // A new over starts with a cleared "this over" list.
    if (inn.needsNewBowler) {
      inn.thisOver.clear();
      inn.overBowlerRuns = 0;
      inn.needsNewBowler = false;
    }

    final striker = inn.batter(ball.strikerId)..retired = false;
    if (ball.nonStrikerId.isNotEmpty) {
      inn.batter(ball.nonStrikerId).retired = false;
    }
    final bowler = inn.bowler(ball.bowlerId);
    inn.currentBowler = ball.bowlerId;

    // Team total and extras.
    inn.runs += ball.totalRuns;
    switch (ball.extra) {
      case ExtraType.wide:
        inn.wides += ball.penaltyRuns + ball.extraRuns;
        bowler.wides++;
      case ExtraType.noBall:
        inn.noBalls += ball.penaltyRuns;
        inn.byes += ball.extraRuns;
        bowler.noBalls++;
      case ExtraType.bye:
        inn.byes += ball.extraRuns;
      case ExtraType.legBye:
        inn.legByes += ball.extraRuns;
      case ExtraType.none:
        break;
    }

    // Batter.
    striker.runs += ball.batRuns;
    if (ball.facedByStriker) striker.balls++;
    if (ball.batRuns == 4) striker.fours++;
    if (ball.batRuns == 6) striker.sixes++;

    // Bowler.
    bowler.runs += ball.bowlerRuns;
    inn.overBowlerRuns += ball.bowlerRuns;
    if (ball.isLegal) {
      bowler.legalBalls++;
      inn.legalBalls++;
    }

    inn.partnershipRuns += ball.totalRuns;
    if (ball.isLegal) inn.partnershipBalls++;
    inn.thisOver.add(ball.label);

    // Strike: odd runs ran swaps ends.
    var onStrike = ball.strikerId;
    var offStrike = ball.nonStrikerId;
    if (ball.runsRan.isOdd) {
      final t = onStrike;
      onStrike = offStrike;
      offStrike = t;
    }

    // Wicket.
    String? outId;
    final wicket = ball.wicket;
    if (wicket != null && !wicket.kind.countsAsWicket) {
      outId = wicket.playerOutId;
      inn.batter(outId)
        ..retired = true
        ..dismissal = 'retired hurt';
    } else if (wicket != null) {
      outId = wicket.playerOutId;
      inn.wickets++;
      final out = inn.batter(outId);
      out.isOut = true;
      out.dismissal = _dismissalText(wicket, ball.bowlerId);
      if (wicket.kind.creditsBowler) bowler.wickets++;
      _creditFielder(inn, wicket);
      inn.fallOfWickets.add(
        FallOfWicket(
          inn.runs,
          inn.wickets,
          outId,
          oversText(inn.legalBalls, config.ballsPerOver),
        ),
      );
      inn.partnershipRuns = 0;
      inn.partnershipBalls = 0;
    }

    // End of over: maiden check and swap ends.
    final overEnded = ball.isLegal && inn.legalBalls % config.ballsPerOver == 0;
    if (overEnded) {
      if (inn.overBowlerRuns == 0) bowler.maidens++;
      final t = onStrike;
      onStrike = offStrike;
      offStrike = t;
      inn.needsNewBowler = true;
      inn.previousOverBowler = ball.bowlerId;
    }

    inn.striker = onStrike == outId || onStrike.isEmpty ? null : onStrike;
    inn.nonStriker = offStrike == outId || offStrike.isEmpty ? null : offStrike;

    _afterBall(state, inn);
  }

  /// Innings end and last-man-standing checks after any ball or event.
  static void _afterBall(MatchState state, InningsState inn) {
    final config = state.config;
    final allOut = inn.wickets >= config.maxWicketsFor(inn.index);
    final oversDone = inn.legalBalls >= config.quotaBalls(inn.index);
    final target = state.targetFor(inn.index);
    final chased = target != null && inn.runs >= target;
    if (allOut || oversDone || chased) {
      inn.isComplete = true;
      return;
    }
    inn.solo =
        config.lastManStanding &&
        !MatchConfig.isSuperOver(inn.index) &&
        inn.wickets >= config.playersPerSide - 1;
    if (inn.solo) {
      // The last batter always faces; there is no partner to swap with.
      final alone = inn.striker ?? inn.nonStriker;
      inn.striker = alone;
      inn.nonStriker = null;
    }
  }

  static void _creditFielder(InningsState inn, Wicket wicket) {
    final f = wicket.fielderId;
    if (f == null || f == substituteFielderId) return;
    final map = switch (wicket.kind) {
      WicketKind.caught => inn.catches,
      WicketKind.stumped => inn.stumpings,
      WicketKind.runOut => inn.runOuts,
      _ => null,
    };
    if (map != null) map[f] = (map[f] ?? 0) + 1;
  }

  /// A batter retiring between balls (retired hurt or retired out).
  static void _applyRetirement(MatchState state, InningsState inn, Ball ball) {
    final wicket = ball.wicket;
    if (wicket == null) return;
    final outId = wicket.playerOutId;
    if (ball.strikerId.isNotEmpty) inn.batter(ball.strikerId);
    if (ball.nonStrikerId.isNotEmpty) inn.batter(ball.nonStrikerId);
    final out = inn.batter(outId);
    if (wicket.kind.countsAsWicket) {
      inn.wickets++;
      out.isOut = true;
      out.dismissal = 'retired out';
      inn.fallOfWickets.add(
        FallOfWicket(
          inn.runs,
          inn.wickets,
          outId,
          oversText(inn.legalBalls, state.config.ballsPerOver),
        ),
      );
    } else {
      out.retired = true;
      out.dismissal = 'retired hurt';
    }
    inn.partnershipRuns = 0;
    inn.partnershipBalls = 0;
    inn.striker = ball.strikerId == outId || ball.strikerId.isEmpty
        ? null
        : ball.strikerId;
    inn.nonStriker = ball.nonStrikerId == outId || ball.nonStrikerId.isEmpty
        ? null
        : ball.nonStrikerId;
    _afterBall(state, inn);
  }

  static String _fielder(String? id) =>
      id == substituteFielderId ? 'sub' : '{${id ?? ''}}';

  static String _dismissalText(Wicket wicket, String bowlerId) {
    // Names are filled in by the scorecard builder; here we keep ids.
    return switch (wicket.kind) {
      WicketKind.bowled => 'b {$bowlerId}',
      WicketKind.caught =>
        wicket.fielderId == bowlerId
            ? 'c & b {$bowlerId}'
            : 'c ${_fielder(wicket.fielderId)} b {$bowlerId}',
      WicketKind.lbw => 'lbw b {$bowlerId}',
      WicketKind.stumped => 'st ${_fielder(wicket.fielderId)} b {$bowlerId}',
      WicketKind.hitWicket => 'hit wicket b {$bowlerId}',
      WicketKind.runOut => 'run out ${_fielder(wicket.fielderId)}',
      WicketKind.retiredOut => 'retired out',
      WicketKind.retiredHurt => 'retired hurt',
    };
  }

  static void _checkCompletion(MatchState state) {
    state.result = null;
    final count = state.innings.length;
    if (count < 2 || count.isOdd) return;
    final first = state.innings[count - 2];
    final second = state.innings[count - 1];
    if (!second.isComplete) return;
    final config = state.config;
    final superOvers = _superOversIn(count);
    final target = state.targetFor(second.index)!;
    if (superOvers > 0) {
      state.result = second.runs >= target
          ? MatchResult(
              winnerTeamId: second.battingTeamId,
              isTie: false,
              margin: '',
              superOvers: superOvers,
            )
          : second.runs == target - 1
          ? MatchResult(isTie: true, margin: '', superOvers: superOvers)
          : MatchResult(
              winnerTeamId: first.battingTeamId,
              isTie: false,
              margin: '',
              superOvers: superOvers,
            );
      return;
    }
    final revised = config.isRevised;
    if (second.runs >= target) {
      final wicketsLeft = config.maxWickets - second.wickets;
      state.result = MatchResult(
        winnerTeamId: second.battingTeamId,
        isTie: false,
        margin: '$wicketsLeft wicket${wicketsLeft == 1 ? '' : 's'}',
        revised: revised,
      );
    } else if (second.runs == target - 1) {
      state.result = MatchResult(isTie: true, margin: '', revised: revised);
    } else {
      final diff = target - 1 - second.runs;
      state.result = MatchResult(
        winnerTeamId: first.battingTeamId,
        isTie: false,
        margin: '$diff run${diff == 1 ? '' : 's'}',
        revised: revised,
      );
    }
  }
}
