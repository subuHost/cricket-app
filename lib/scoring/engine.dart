import 'ball.dart';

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
  });

  final String teamAId;
  final String teamBId;
  final String battingFirstTeamId;
  final int overs;
  final int ballsPerOver;
  final int playersPerSide;

  String get battingSecondTeamId =>
      battingFirstTeamId == teamAId ? teamBId : teamAId;

  int get maxLegalBalls => overs * ballsPerOver;

  /// An innings ends when this many wickets fall (last batter has no partner).
  int get maxWickets => playersPerSide - 1;
}

class MatchResult {
  const MatchResult({this.winnerTeamId, required this.isTie, required this.margin});

  final String? winnerTeamId;
  final bool isTie;

  /// e.g. "12 runs" or "4 wickets". Empty for a tie.
  final String margin;
}

class MatchState {
  MatchState(this.config);

  final MatchConfig config;
  final List<InningsState> innings = [];
  int lastSeq = 0;
  MatchResult? result;

  InningsState? get current => innings.isEmpty ? null : innings.last;

  /// Runs needed to win in the second innings, or null in the first.
  int? get target => innings.length > 1 ? innings[0].runs + 1 : null;

  bool get isComplete => result != null;

  /// Whether the scorer should start the next innings.
  bool get awaitingSecondInnings =>
      innings.length == 1 && innings[0].isComplete && result == null;

  int? get runsNeeded {
    final t = target;
    if (t == null) return null;
    return t - innings[1].runs;
  }

  int? get ballsRemaining {
    final c = current;
    if (c == null) return null;
    return config.maxLegalBalls - c.legalBalls;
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
  /// [secondInningsStarted] lets the second innings exist before its first
  /// ball, so the scorer can pick openers.
  static MatchState replay(
    MatchConfig config,
    List<Ball> balls, {
    bool secondInningsStarted = false,
  }) {
    final state = MatchState(config);
    final sorted = [...balls]..sort((a, b) => a.seq.compareTo(b.seq));

    state.innings.add(
      InningsState(
        index: 0,
        battingTeamId: config.battingFirstTeamId,
        bowlingTeamId: config.battingSecondTeamId,
      ),
    );

    for (final ball in sorted) {
      while (ball.innings >= state.innings.length) {
        state.innings.last.isComplete = true;
        _startSecondInnings(state);
      }
      final inn = state.innings[ball.innings];
      _apply(state, inn, ball);
      state.lastSeq = ball.seq;
    }

    if (secondInningsStarted && state.innings.length == 1) {
      state.innings[0].isComplete = true;
      _startSecondInnings(state);
    }

    _checkCompletion(state);
    return state;
  }

  static void _startSecondInnings(MatchState state) {
    state.innings.add(
      InningsState(
        index: 1,
        battingTeamId: state.config.battingSecondTeamId,
        bowlingTeamId: state.config.battingFirstTeamId,
      ),
    );
  }

  static void _apply(MatchState state, InningsState inn, Ball ball) {
    final config = state.config;

    // A new over starts with a cleared "this over" list.
    if (inn.needsNewBowler) {
      inn.thisOver.clear();
      inn.overBowlerRuns = 0;
      inn.needsNewBowler = false;
    }

    final striker = inn.batter(ball.strikerId);
    inn.batter(ball.nonStrikerId);
    final bowler = inn.bowler(ball.bowlerId);
    inn.currentBowler = ball.bowlerId;

    // Team total and extras.
    inn.runs += ball.totalRuns;
    switch (ball.extra) {
      case ExtraType.wide:
        inn.wides += 1 + ball.extraRuns;
        bowler.wides++;
      case ExtraType.noBall:
        inn.noBalls += 1;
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
    if (wicket != null) {
      outId = wicket.playerOutId;
      inn.wickets++;
      final out = inn.batter(outId);
      out.isOut = true;
      out.dismissal = _dismissalText(wicket, ball.bowlerId);
      if (wicket.kind.creditsBowler) bowler.wickets++;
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
    final overEnded =
        ball.isLegal && inn.legalBalls % config.ballsPerOver == 0;
    if (overEnded) {
      if (inn.overBowlerRuns == 0) bowler.maidens++;
      final t = onStrike;
      onStrike = offStrike;
      offStrike = t;
      inn.needsNewBowler = true;
      inn.previousOverBowler = ball.bowlerId;
    }

    inn.striker = onStrike == outId ? null : onStrike;
    inn.nonStriker = offStrike == outId ? null : offStrike;

    // Innings end.
    final allOut = inn.wickets >= config.maxWickets;
    final oversDone = inn.legalBalls >= config.maxLegalBalls;
    final chased = inn.index == 1 && inn.runs >= state.innings[0].runs + 1;
    if (allOut || oversDone || chased) inn.isComplete = true;
  }

  static String _dismissalText(Wicket wicket, String bowlerId) {
    // Names are filled in by the scorecard builder; here we keep ids.
    return switch (wicket.kind) {
      WicketKind.bowled => 'b {$bowlerId}',
      WicketKind.caught => wicket.fielderId == bowlerId
          ? 'c & b {$bowlerId}'
          : 'c {${wicket.fielderId ?? ''}} b {$bowlerId}',
      WicketKind.lbw => 'lbw b {$bowlerId}',
      WicketKind.stumped => 'st {${wicket.fielderId ?? ''}} b {$bowlerId}',
      WicketKind.hitWicket => 'hit wicket b {$bowlerId}',
      WicketKind.runOut => 'run out {${wicket.fielderId ?? ''}}',
      WicketKind.retiredOut => 'retired out',
    };
  }

  static void _checkCompletion(MatchState state) {
    if (state.innings.length < 2) return;
    final first = state.innings[0];
    final second = state.innings[1];
    if (!second.isComplete) return;
    final config = state.config;
    if (second.runs > first.runs) {
      final wicketsLeft = config.maxWickets - second.wickets;
      state.result = MatchResult(
        winnerTeamId: second.battingTeamId,
        isTie: false,
        margin: '$wicketsLeft wicket${wicketsLeft == 1 ? '' : 's'}',
      );
    } else if (second.runs == first.runs) {
      state.result = const MatchResult(isTie: true, margin: '');
    } else {
      final diff = first.runs - second.runs;
      state.result = MatchResult(
        winnerTeamId: first.battingTeamId,
        isTie: false,
        margin: '$diff run${diff == 1 ? '' : 's'}',
      );
    }
  }
}
