import 'ball.dart';
import 'engine.dart';

/// Something worth highlighting on a ball. Fours and sixes are highlights
/// (useful for video clips) but not key moments.
enum CommentaryMoment {
  four,
  six,
  wicket,
  fifty,
  hundred,
  fiveWickets,
  hatTrick,
  inningsEnd;

  bool get isKey => this != four && this != six;
}

/// One line of automatic commentary, in English and Hindi.
///
/// The text holds player ids as `{id}` and team ids as `{team:id}`, like the
/// dismissal text on batters; [Commentary.resolve] fills in the names. That
/// way a line never goes stale when a name is fixed later.
class CommentaryLine {
  const CommentaryLine({
    required this.seq,
    required this.innings,
    required this.over,
    required this.en,
    required this.hi,
    this.moments = const {},
  });

  /// The ball this line describes.
  final int seq;
  final int innings;

  /// "4.3": four overs done, third ball. A wide or no-ball has the number of
  /// the ball that is bowled again.
  final String over;
  final String en;
  final String hi;
  final Set<CommentaryMoment> moments;

  /// A wicket, milestone or end of innings.
  bool get isKey => moments.any((m) => m.isKey);

  String text(String language) => language == 'hi' ? hi : en;
}

class Commentary {
  /// Fills `{id}` with player names and `{team:id}` with team names.
  static String resolve(
    String text,
    Map<String, String> names,
    Map<String, String> teamNames,
  ) => text.replaceAllMapped(RegExp(r'\{([^}]*)\}'), (m) {
    final key = m[1]!;
    if (key.startsWith('team:')) return teamNames[key.substring(5)] ?? '';
    if (key.isEmpty) return '';
    return names[key] ?? 'Player';
  });
}

/// Writes the commentary while the engine replays the balls. It sees the
/// state right after each ball and works back to what changed.
class CommentaryWriter {
  CommentaryWriter(this.state);

  final MatchState state;

  /// Team runs at the start of each over, by "innings:over".
  final Map<String, int> _overStart = {};

  /// Wickets in a row for each bowler, by "innings:bowler" (for hat-tricks).
  final Map<String, int> _streak = {};

  int get _bpo => state.config.ballsPerOver;

  void write(InningsState inn, Ball ball, {required bool wasComplete}) {
    final legalBefore =
        inn.legalBalls - (ball.isLegal && !ball.isEvent ? 1 : 0);
    final over = '${legalBefore ~/ _bpo}.${legalBefore % _bpo + 1}';
    final en = <String>[];
    final hi = <String>[];
    final moments = <CommentaryMoment>{};

    if (ball.isEvent) {
      _retirement(ball, en, hi);
    } else {
      _delivery(inn, ball, legalBefore, en, hi, moments);
    }

    if (!wasComplete && inn.isComplete) {
      _inningsEnd(inn, en, hi);
      moments.add(CommentaryMoment.inningsEnd);
    }

    state.commentary.add(
      CommentaryLine(
        seq: ball.seq,
        innings: inn.index,
        over: over,
        en: en.join(' '),
        hi: hi.join(' '),
        moments: moments,
      ),
    );
  }

  static String _pick(List<String> options, int seq) =>
      options[seq % options.length];

  static String _runs(int n) => n == 1 ? '1 run' : '$n runs';

  void _retirement(Ball ball, List<String> en, List<String> hi) {
    final out = '{${ball.wicket?.playerOutId ?? ''}}';
    if (ball.wicket?.kind == WicketKind.retiredOut) {
      en.add('$out is retired out.');
      hi.add('$out रिटायर्ड आउट।');
    } else {
      en.add('$out retires hurt.');
      hi.add('$out रिटायर्ड हर्ट।');
    }
  }

  void _delivery(
    InningsState inn,
    Ball ball,
    int legalBefore,
    List<String> en,
    List<String> hi,
    Set<CommentaryMoment> moments,
  ) {
    final bowler = '{${ball.bowlerId}}';
    final striker = '{${ball.strikerId}}';
    final seq = ball.seq;
    final runsBefore = inn.runs - ball.totalRuns;
    if (legalBefore % _bpo == 0) {
      _overStart.putIfAbsent(
        '${inn.index}:${legalBefore ~/ _bpo}',
        () => runsBefore,
      );
    }

    en.add('$bowler to $striker,');
    hi.add('$bowler की गेंद पर $striker,');

    // What happened: extras first, then runs off the bat or the wicket.
    final bat = ball.batRuns;
    final wicket = ball.wicket;
    switch (ball.extra) {
      case ExtraType.wide:
        final total = ball.penaltyRuns + ball.extraRuns;
        en.add(total == 1 ? 'wide.' : 'wide, ${_runs(total)}.');
        hi.add(total == 1 ? 'वाइड।' : 'वाइड, $total रन।');
      case ExtraType.noBall:
        if (bat == 4 || bat == 6) {
          en.add(bat == 4 ? 'no ball, and FOUR!' : 'no ball, and SIX!');
          hi.add(bat == 4 ? 'नो बॉल, और चौका!' : 'नो बॉल, और छक्का!');
        } else if (bat > 0) {
          en.add('no ball, ${_runs(bat)} off the bat.');
          hi.add('नो बॉल, बल्ले से $bat रन।');
        } else {
          en.add('no ball.');
          hi.add('नो बॉल।');
        }
        if (ball.extraRuns > 0) {
          en.add('${ball.extraRuns} bye${ball.extraRuns == 1 ? '' : 's'}.');
          hi.add('${ball.extraRuns} बाई।');
        }
      case ExtraType.bye:
        final n = ball.extraRuns;
        en.add('$n bye${n == 1 ? '' : 's'}.');
        hi.add('$n बाई।');
      case ExtraType.legBye:
        final n = ball.extraRuns;
        en.add('$n leg bye${n == 1 ? '' : 's'}.');
        hi.add('$n लेग बाई।');
      case ExtraType.none:
        if (wicket != null && bat == 0) break;
        switch (bat) {
          case 0:
            en.add(_pick(['no run.', 'dot ball.', 'defended, no run.'], seq));
            hi.add(
              _pick([
                'कोई रन नहीं।',
                'डॉट बॉल।',
                'रोक दिया, कोई रन नहीं।',
              ], seq),
            );
          case 1:
            en.add(_pick(['1 run.', 'pushed for a single.'], seq));
            hi.add(_pick(['1 रन।', 'एक रन लिया।'], seq));
          case 4:
            en.add(
              _pick([
                'FOUR! Cracking shot.',
                'FOUR! Races away to the boundary.',
                'FOUR!',
              ], seq),
            );
            hi.add(
              _pick([
                'चौका! शानदार शॉट।',
                'चौका! गेंद सीमा रेखा के पार।',
                'चौका!',
              ], seq),
            );
          case 6:
            en.add(
              _pick(['SIX! Huge hit.', 'SIX! Out of the ground.', 'SIX!'], seq),
            );
            hi.add(
              _pick([
                'छक्का! बड़ा शॉट।',
                'छक्का! गेंद मैदान के बाहर।',
                'छक्का!',
              ], seq),
            );
          default:
            en.add('${_runs(bat)}.');
            hi.add('$bat रन।');
        }
    }
    if (bat == 4) moments.add(CommentaryMoment.four);
    if (bat == 6) moments.add(CommentaryMoment.six);

    if (wicket != null) _wicket(inn, ball, wicket, en, hi, moments);

    _milestones(inn, ball, wicket, en, hi, moments);

    final overEnded = ball.isLegal && inn.legalBalls % _bpo == 0;
    if (overEnded) _overEnd(inn, en, hi);
  }

  void _wicket(
    InningsState inn,
    Ball ball,
    Wicket wicket,
    List<String> en,
    List<String> hi,
    Set<CommentaryMoment> moments,
  ) {
    final out = '{${wicket.playerOutId}}';
    final f = wicket.fielderId;
    final sub = f == substituteFielderId;
    final fielder = '{${f ?? ''}}';
    switch (wicket.kind) {
      case WicketKind.bowled:
        en.add('OUT! Bowled.');
        hi.add('आउट! बोल्ड।');
      case WicketKind.caught:
        if (f == ball.bowlerId) {
          en.add('OUT! Caught and bowled.');
          hi.add('आउट! कॉट एंड बोल्ड।');
        } else if (sub) {
          en.add('OUT! Caught by the substitute.');
          hi.add('आउट! सब्स्टीट्यूट ने कैच पकड़ा।');
        } else if (f != null) {
          en.add('OUT! Caught by $fielder.');
          hi.add('आउट! $fielder ने कैच पकड़ा।');
        } else {
          en.add('OUT! Caught.');
          hi.add('आउट! कैच।');
        }
      case WicketKind.lbw:
        en.add('OUT! LBW.');
        hi.add('आउट! एलबीडब्ल्यू।');
      case WicketKind.stumped:
        en.add(
          f == null || sub ? 'OUT! Stumped.' : 'OUT! Stumped by $fielder.',
        );
        hi.add(
          f == null || sub ? 'आउट! स्टंप आउट।' : 'आउट! $fielder ने स्टंप किया।',
        );
      case WicketKind.hitWicket:
        en.add('OUT! Hit wicket.');
        hi.add('आउट! हिट विकेट।');
      case WicketKind.runOut:
        final by = f == null
            ? ''
            : sub
            ? ' by the substitute'
            : ' by $fielder';
        final byHi = f == null
            ? ''
            : sub
            ? ' (सब्स्टीट्यूट)'
            : ' ($fielder)';
        en.add('OUT! $out is run out$by.');
        hi.add('आउट! $out रन आउट$byHi।');
      case WicketKind.retiredOut:
        en.add('$out is retired out.');
        hi.add('$out रिटायर्ड आउट।');
      case WicketKind.retiredHurt:
        en.add('$out retires hurt.');
        hi.add('$out रिटायर्ड हर्ट।');
    }
    if (!wicket.kind.countsAsWicket) return;
    moments.add(CommentaryMoment.wicket);
    final line = inn.batters[wicket.playerOutId];
    final score = '${line?.runs ?? 0} (${line?.balls ?? 0})';
    en.add('$out $score.');
    hi.add('$out $score।');
  }

  void _milestones(
    InningsState inn,
    Ball ball,
    Wicket? wicket,
    List<String> en,
    List<String> hi,
    Set<CommentaryMoment> moments,
  ) {
    // Batter: fifty and hundred.
    final s = inn.batters[ball.strikerId];
    if (s != null && ball.batRuns > 0) {
      final before = s.runs - ball.batRuns;
      if (before < 100 && s.runs >= 100) {
        moments.add(CommentaryMoment.hundred);
        en.add('HUNDRED for {${s.playerId}}! ${s.runs} off ${s.balls} balls.');
        hi.add('{${s.playerId}} का शतक! ${s.balls} गेंदों में ${s.runs} रन।');
      } else if (before < 50 && s.runs >= 50) {
        moments.add(CommentaryMoment.fifty);
        en.add('Fifty for {${s.playerId}}! ${s.runs} off ${s.balls} balls.');
        hi.add(
          '{${s.playerId}} का अर्धशतक! ${s.balls} गेंदों में ${s.runs} रन।',
        );
      }
    }

    // Partnership of 50.
    if (wicket == null &&
        inn.partnershipRuns >= 50 &&
        inn.partnershipRuns - ball.totalRuns < 50) {
      en.add('50 partnership.');
      hi.add('50 रन की साझेदारी।');
    }

    // Bowler: hat-trick and five wickets.
    final key = '${inn.index}:${ball.bowlerId}';
    final credited = wicket != null && wicket.kind.creditsBowler;
    if (!credited) {
      _streak[key] = 0;
      return;
    }
    final streak = (_streak[key] ?? 0) + 1;
    _streak[key] = streak;
    final b = '{${ball.bowlerId}}';
    if (streak == 3) {
      moments.add(CommentaryMoment.hatTrick);
      en.add('HAT-TRICK for $b!');
      hi.add('$b की हैट्रिक!');
    } else if (streak == 2) {
      en.add('$b is on a hat-trick.');
      hi.add('$b हैट्रिक पर हैं।');
    }
    if (inn.bowlers[ball.bowlerId]?.wickets == 5) {
      moments.add(CommentaryMoment.fiveWickets);
      en.add('Five wickets for $b!');
      hi.add('$b के 5 विकेट!');
    }
  }

  void _overEnd(InningsState inn, List<String> en, List<String> hi) {
    final overNo = inn.legalBalls ~/ _bpo;
    final start = _overStart['${inn.index}:${overNo - 1}'] ?? 0;
    final runs = inn.runs - start;
    final team = '{team:${inn.battingTeamId}}';
    final score = '${inn.runs}/${inn.wickets}';
    en.add('End of over $overNo: ${_runs(runs)}, $team $score.');
    hi.add('ओवर $overNo खत्म: $runs रन, $team $score।');
    if (inn.overBowlerRuns == 0) {
      en.add('Maiden over.');
      hi.add('मेडन ओवर।');
    }
  }

  void _inningsEnd(InningsState inn, List<String> en, List<String> hi) {
    final bat = '{team:${inn.battingTeamId}}';
    final bowl = '{team:${inn.bowlingTeamId}}';
    final overs = oversText(inn.legalBalls, _bpo);
    en.add('End of innings: $bat ${inn.runs}/${inn.wickets} ($overs ov).');
    hi.add('पारी खत्म: $bat ${inn.runs}/${inn.wickets} ($overs ओवर)।');
    final target = state.targetFor(inn.index);
    if (target == null) return;
    if (inn.runs >= target) {
      en.add('$bat reach the target!');
      hi.add('$bat ने लक्ष्य हासिल किया!');
    } else if (inn.runs == target - 1) {
      en.add('Scores are level!');
      hi.add('स्कोर बराबर!');
    } else {
      en.add('$bowl defend the total!');
      hi.add('$bowl ने स्कोर बचा लिया!');
    }
  }
}
