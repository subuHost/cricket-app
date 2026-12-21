import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/matches/data/scoring_prefs.dart';
import 'package:cricket_app/features/matches/presentation/ball_history_page.dart';
import 'package:cricket_app/features/matches/presentation/wagon_wheel.dart';
import 'package:cricket_app/features/matches/presentation/revised_target_dialog.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// The ball-by-ball scoring screen.
///
/// Writes are not awaited, so scoring keeps working without internet:
/// Firestore saves each ball on the phone straight away and uploads it when
/// the connection returns.
class ScoringPage extends StatefulWidget {
  const ScoringPage({super.key, required this.matchId});

  final String matchId;

  @override
  State<ScoringPage> createState() => _ScoringPageState();
}

class _ScoringPageState extends State<ScoringPage> {
  final _uid = AuthService.instance.uid!;

  StreamSubscription<CricketMatch?>? _matchSub;
  StreamSubscription<List<Ball>>? _ballSub;
  CricketMatch? _match;
  List<Ball> _balls = [];

  // Choices made on this phone that the next ball will use.
  String? _pendingStriker;
  String? _pendingNonStriker;
  String? _pendingBowler;
  bool _swapStrike = false;

  /// Seq of a ball sent but not yet seen in the stream (blocks double taps).
  int? _awaitingSeq;

  /// Ask where each scoring shot went (wagon wheel). Saved on this phone.
  bool _askShotZone = true;

  @override
  void initState() {
    super.initState();
    ScoringPrefs.askShotZone().then((v) {
      if (mounted) setState(() => _askShotZone = v);
    });
    _matchSub = context
        .read(matchRepositoryProvider)
        .match(widget.matchId)
        .listen((m) => setState(() => _match = m), onError: _onStreamError);
    _ballSub = context
        .read(matchRepositoryProvider)
        .balls(widget.matchId)
        .listen((b) {
          setState(() {
            _balls = b;
            final last = b.isEmpty ? 0 : b.last.seq;
            if (_awaitingSeq != null && last >= _awaitingSeq!) {
              _awaitingSeq = null;
            }
          });
        }, onError: _onStreamError);
  }

  /// Lost access or connection: tell the scorer instead of crashing.
  void _onStreamError(Object error) {
    if (mounted) showMessage(context, error.toString());
  }

  @override
  void dispose() {
    _matchSub?.cancel();
    _ballSub?.cancel();
    super.dispose();
  }

  void _clearPending() {
    _pendingStriker = null;
    _pendingNonStriker = null;
    _pendingBowler = null;
    _swapStrike = false;
  }

  @override
  Widget build(BuildContext context) {
    final m = _match;
    if (m == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final state = MatchScoring.stateFor(m, _balls);
    final inn = state.current!;

    return Scaffold(
      appBar: AppBar(
        title: Text(m.title),
        actions: [
          IconButton(
            tooltip: _askShotZone
                ? tr('Wagon wheel: on (tap to turn off)')
                : tr('Wagon wheel: off (tap to turn on)'),
            icon: Icon(
              _askShotZone ? Icons.track_changes : Icons.highlight_off,
            ),
            onPressed: () {
              final next = !_askShotZone;
              setState(() => _askShotZone = next);
              ScoringPrefs.setAskShotZone(next);
              showMessage(
                context,
                next
                    ? tr(
                        'Wagon wheel on: you will be asked where each shot went.',
                      )
                    : tr(
                        'Wagon wheel off: shots are saved without a direction.',
                      ),
              );
            },
          ),
          if (_canRevise(m, state))
            IconButton(
              tooltip: tr('Revised target'),
              icon: const Icon(Icons.cloud),
              onPressed: () => _reviseTarget(m, state),
            ),
          IconButton(
            tooltip: tr('Edit balls'),
            icon: const Icon(Icons.history),
            onPressed: _balls.isEmpty || m.activeScorerUid != _uid
                ? null
                : () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            BallHistoryPage(match: m, balls: _balls),
                      ),
                    );
                    if (mounted) setState(_clearPending);
                  },
          ),
          IconButton(
            tooltip: tr('Undo'),
            icon: const Icon(Icons.undo),
            onPressed: _balls.isEmpty || m.activeScorerUid != _uid
                ? null
                : () => _undo(m),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            _ScoreHeader(
              match: m,
              state: state,
              striker: _striker(inn),
              nonStriker: _nonStriker(inn),
              bowler: _bowler(inn),
            ),
            const Divider(height: 1),
            Expanded(child: _body(m, state, inn)),
          ],
        ),
      ),
    );
  }

  String? _striker(InningsState inn) {
    final s = inn.striker ?? _pendingStriker;
    final n = inn.nonStriker ?? _pendingNonStriker;
    return _swapStrike ? n : s;
  }

  String? _nonStriker(InningsState inn) {
    final s = inn.striker ?? _pendingStriker;
    final n = inn.nonStriker ?? _pendingNonStriker;
    return _swapStrike ? s : n;
  }

  String? _bowler(InningsState inn) =>
      inn.needsNewBowler ? _pendingBowler : inn.currentBowler;

  Widget _body(CricketMatch m, MatchState state, InningsState inn) {
    if (m.status == MatchStatus.completed) {
      return _Centered(
        children: [
          Text(m.resultText, style: Theme.of(context).textTheme.titleLarge),
        ],
      );
    }
    if (m.activeScorerUid != _uid) {
      return _Centered(
        children: [
          const Icon(Icons.lock, size: 48),
          const SizedBox(height: 12),
          Text(tr('Another phone is scoring this match.')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => runSafely(
              context,
              () => context.read(matchRepositoryProvider).takeOverScoring(m.id),
            ),
            child: Text(tr('Take over scoring')),
          ),
        ],
      );
    }
    if (state.isComplete) {
      final snapshot = MatchScoring.snapshotFor(m, state);
      return _Centered(
        children: [
          Text(
            snapshot.resultText,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () async {
              final ok = await runSafely(
                context,
                () => context
                    .read(matchRepositoryProvider)
                    .completeMatch(m, snapshot),
              );
              if (ok && mounted) Navigator.pop(context);
            },
            icon: const Icon(Icons.flag),
            label: Text(tr('Finish match')),
          ),
          if (state.canStartSuperOver) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _startNextInnings(m, state),
              icon: const Icon(Icons.bolt),
              label: Text(
                state.superOvers == 0
                    ? tr('Play a super over')
                    : tr('Play another super over'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'One over each, 2 wickets. The side that batted second bats first.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ],
      );
    }
    if (state.awaitingNextInnings) {
      final superOver = MatchSnapshot.inningsLabel(inn.index);
      final nextOvers = m.config.oversFor(inn.index + 1);
      return _Centered(
        children: [
          if (superOver.isNotEmpty)
            Text(tr(superOver), style: Theme.of(context).textTheme.titleMedium),
          Text(
            '${tr('Target')}: ${state.nextTarget}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (inn.index == 0 && m.config.isRevised)
            Text('${tr('Revised')}: $nextOvers ${tr('overs')}'),
          const SizedBox(height: 16),
          if (inn.index == 0) ...[
            OutlinedButton.icon(
              onPressed: () => _reviseTarget(m, state),
              icon: const Icon(Icons.cloud),
              label: Text(tr('Revised target')),
            ),
            const SizedBox(height: 8),
          ],
          FilledButton(
            onPressed: () => _startNextInnings(m, state),
            child: Text(
              inn.index == 0 ? tr('Start 2nd innings') : tr('Start the chase'),
            ),
          ),
        ],
      );
    }

    final battingXi = m.xiOf(inn.battingTeamId);
    final bowlingXi = m.xiOf(inn.bowlingTeamId);
    final striker = _striker(inn);
    final nonStriker = _nonStriker(inn);
    final bowler = _bowler(inn);

    // Ask for whoever is missing before the next ball. With last man
    // standing, the last batter bats alone.
    if (striker == null || (nonStriker == null && !inn.solo)) {
      final dismissed = inn.batters.values
          .where((b) => b.isOut)
          .map((b) => b.playerId)
          .toSet();
      final available = battingXi
          .where(
            (id) =>
                !dismissed.contains(id) && id != striker && id != nonStriker,
          )
          .toList();
      final pickingStriker = striker == null;
      return _PlayerChooser(
        title: inn.batters.isEmpty
            ? (pickingStriker ? tr('Select striker') : tr('Select non-striker'))
            : tr('Select new batter'),
        players: available,
        names: m.playerNames,
        subtitle: (id) =>
            inn.batters[id]?.retired == true ? tr('Retired hurt') : null,
        onPick: (id) => setState(() {
          // The pad (and its swap button) is hidden while someone is missing,
          // so no swap is in effect here.
          _swapStrike = false;
          if (pickingStriker) {
            _pendingStriker = id;
          } else {
            _pendingNonStriker = id;
          }
        }),
      );
    }
    if (bowler == null) {
      final options = bowlingXi
          .where((id) => id != inn.previousOverBowler)
          .toList();
      return _PlayerChooser(
        title: tr('Select bowler'),
        players: options,
        names: m.playerNames,
        subtitle: (id) {
          final line = inn.bowlers[id];
          if (line == null) return null;
          return '${line.wickets}-${line.runs} (${oversText(line.legalBalls, m.ballsPerOver)})';
        },
        onPick: (id) => setState(() => _pendingBowler = id),
      );
    }

    return _ScoringPad(
      enabled: _awaitingSeq == null,
      onRuns: (r) => _runs(m, state, r),
      onExtra: (type) => _extraDialog(m, state, type),
      onWicket: () => _wicketDialog(m, state),
      onSwap: inn.solo
          ? null
          : () => setState(() => _swapStrike = !_swapStrike),
      onRetire: () => _retireDialog(m, state),
      onChangeBowler: inn.thisOver.isEmpty || inn.needsNewBowler
          ? null
          : () => setState(() {
              // Bowler injured mid-over: pick a replacement.
              _pendingBowler = null;
              _forceBowlerChange = true;
            }),
      forceBowlerPicker: _forceBowlerChange
          ? _PlayerChooser(
              title: tr('Select bowler'),
              players: bowlingXi
                  .where((id) => id != inn.currentBowler)
                  .toList(),
              names: m.playerNames,
              onPick: (id) => setState(() {
                _overrideBowler = id;
                _forceBowlerChange = false;
              }),
            )
          : null,
    );
  }

  bool _forceBowlerChange = false;
  String? _overrideBowler;

  /// Opens the next innings: the 2nd innings, a super over, or the second
  /// half of a super over.
  void _startNextInnings(CricketMatch m, MatchState state) {
    _clearPending();
    m
      ..inningsStarted = state.innings.length + 1
      ..secondInningsStarted = true;
    final next = MatchScoring.stateFor(m, _balls);
    context
        .read(matchRepositoryProvider)
        .startNextInnings(m, MatchScoring.snapshotFor(m, next))
        .catchError((Object e) {
          if (mounted) showMessage(context, e.toString());
        });
    setState(() {});
  }

  /// A target can be revised from the innings break until the chase ends.
  bool _canRevise(CricketMatch m, MatchState state) =>
      m.activeScorerUid == _uid &&
      m.status == MatchStatus.live &&
      !state.isComplete &&
      state.innings[0].isComplete &&
      state.innings.length <= 2;

  Future<void> _reviseTarget(CricketMatch m, MatchState state) async {
    final choice = await showDialog<RevisedTargetChoice>(
      context: context,
      builder: (_) => RevisedTargetDialog(match: m, state: state),
    );
    if (choice == null || !mounted) return;
    // Full overs and the normal target is no revision at all.
    final plain =
        choice.overs == null && choice.target == state.innings[0].runs + 1;
    m
      ..revisedOvers = plain ? null : choice.overs
      ..revisedTarget = plain ? null : choice.target;
    final next = MatchScoring.stateFor(m, _balls);
    setState(() {});
    context
        .read(matchRepositoryProvider)
        .setRevisedTarget(
          m,
          overs: m.revisedOvers,
          target: m.revisedTarget,
          snapshot: MatchScoring.snapshotFor(m, next),
        )
        .catchError((Object e) {
          if (mounted) showMessage(context, e.toString());
        });
  }

  /// Runs off the bat. With the wagon wheel on, asks where the shot went
  /// first (the scorer can skip).
  Future<void> _runs(CricketMatch m, MatchState state, int runs) async {
    int? zone;
    if (runs > 0 && _askShotZone) {
      zone = await showShotZonePicker(context, runs: runs);
      if (!mounted) return;
    }
    _record(m, state, batRuns: runs, shotZone: zone);
  }

  void _record(
    CricketMatch m,
    MatchState state, {
    int batRuns = 0,
    ExtraType extra = ExtraType.none,
    int extraRuns = 0,
    Wicket? wicket,
    int? shotZone,
  }) {
    final inn = state.current!;
    final striker = _striker(inn)!;
    final nonStriker = _nonStriker(inn) ?? '';
    final bowler = _overrideBowler ?? _bowler(inn)!;
    final rules = m.rules;
    final ball = Ball(
      seq: state.lastSeq + 1,
      innings: inn.index,
      strikerId: striker,
      nonStrikerId: nonStriker,
      bowlerId: bowler,
      batRuns: batRuns,
      extra: extra,
      extraRuns: extraRuns,
      wicket: wicket,
      scorerUid: _uid,
      shotZone: shotZone,
      penalty: switch (extra) {
        ExtraType.wide => rules.wideRuns,
        ExtraType.noBall => rules.noBallRuns,
        _ => null,
      },
      countsAsBall: switch (extra) {
        ExtraType.wide => rules.wideCountsAsBall,
        ExtraType.noBall => rules.noBallCountsAsBall,
        _ => false,
      },
    );
    _send(m, ball);
  }

  void _send(CricketMatch m, Ball ball) {
    final next = MatchScoring.stateFor(m, [..._balls, ball]);
    setState(() {
      _awaitingSeq = ball.seq;
      _clearPending();
      if (!ball.isEvent) _overrideBowler = null;
    });
    context
        .read(matchRepositoryProvider)
        .recordBall(m, ball, MatchScoring.snapshotFor(m, next))
        .catchError((Object e) {
          if (!mounted) return;
          setState(() => _awaitingSeq = null);
          showMessage(
            context,
            e.toString().contains('permission-denied')
                ? 'This ball was not saved: another phone already recorded it or took over scoring.'
                : e.toString(),
          );
        });
  }

  void _undo(CricketMatch m) {
    final last = _balls.last;
    final remaining = _balls.sublist(0, _balls.length - 1);
    final state = MatchScoring.afterRemoving(m, last, remaining);
    setState(_clearPending);
    context
        .read(matchRepositoryProvider)
        .undoBall(m, last, MatchScoring.snapshotFor(m, state))
        .catchError((Object e) {
          if (mounted) showMessage(context, e.toString());
        });
  }

  Future<void> _extraDialog(
    CricketMatch m,
    MatchState state,
    ExtraType type,
  ) async {
    final label = switch (type) {
      ExtraType.wide => tr('Wide'),
      ExtraType.noBall => tr('No ball'),
      ExtraType.bye => tr('Bye'),
      ExtraType.legBye => tr('Leg bye'),
      ExtraType.none => '',
    };
    final isByes = type == ExtraType.bye || type == ExtraType.legBye;
    final options = isByes ? [1, 2, 3, 4] : [0, 1, 2, 3, 4, 6];
    final runs = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(
          type == ExtraType.noBall
              ? '$label: runs off the bat'
              : type == ExtraType.wide
              ? '$label: extra runs ran'
              : '$label: runs',
        ),
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in options)
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(ctx, r),
                  child: Text('$r'),
                ),
            ],
          ),
        ],
      ),
    );
    if (runs == null) return;
    switch (type) {
      case ExtraType.noBall:
        _record(m, state, extra: type, batRuns: runs);
      default:
        _record(m, state, extra: type, extraRuns: runs);
    }
  }

  /// Retired hurt (can come back later) or retired out, between balls.
  Future<void> _retireDialog(CricketMatch m, MatchState state) async {
    final inn = state.current!;
    final striker = _striker(inn)!;
    final nonStriker = _nonStriker(inn);
    var who = striker;
    var kind = WicketKind.retiredHurt;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(tr('Retire batter')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RadioGroup<String>(
                groupValue: who,
                onChanged: (v) => setLocal(() => who = v!),
                child: Column(
                  children: [
                    for (final id in [striker, ?nonStriker])
                      RadioListTile<String>(
                        dense: true,
                        value: id,
                        title: Text(m.nameOf(id)),
                      ),
                  ],
                ),
              ),
              SegmentedButton<WicketKind>(
                segments: [
                  ButtonSegment(
                    value: WicketKind.retiredHurt,
                    label: Text(tr('Retired hurt')),
                  ),
                  ButtonSegment(
                    value: WicketKind.retiredOut,
                    label: Text(tr('Retired out')),
                  ),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setLocal(() => kind = s.first),
              ),
              const SizedBox(height: 8),
              Text(
                kind == WicketKind.retiredHurt
                    ? tr('Not a wicket. The batter can bat again later.')
                    : tr('Counts as a wicket.'),
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr('Retire')),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final ball = Ball(
      seq: state.lastSeq + 1,
      innings: inn.index,
      strikerId: striker,
      nonStrikerId: nonStriker ?? '',
      bowlerId: _overrideBowler ?? _bowler(inn) ?? '',
      wicket: Wicket(kind: kind, playerOutId: who),
      scorerUid: _uid,
      isEvent: true,
    );
    _send(m, ball);
  }

  Future<void> _wicketDialog(CricketMatch m, MatchState state) async {
    final inn = state.current!;
    final result = await showDialog<_WicketInput>(
      context: context,
      builder: (_) => _WicketDialog(
        match: m,
        striker: _striker(inn)!,
        nonStriker: _nonStriker(inn),
        bowlingXi: m.xiOf(inn.bowlingTeamId),
      ),
    );
    if (result == null) return;
    _record(
      m,
      state,
      batRuns:
          result.extra == ExtraType.none || result.extra == ExtraType.noBall
          ? result.runs
          : 0,
      extra: result.extra,
      extraRuns: result.extra == ExtraType.wide ? result.runs : 0,
      wicket: result.wicket,
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

class _ScoreHeader extends StatelessWidget {
  const _ScoreHeader({
    required this.match,
    required this.state,
    required this.striker,
    required this.nonStriker,
    required this.bowler,
  });

  final CricketMatch match;
  final MatchState state;
  final String? striker;
  final String? nonStriker;
  final String? bowler;

  @override
  Widget build(BuildContext context) {
    final inn = state.current!;
    final text = Theme.of(context).textTheme;
    final team = match.team(inn.battingTeamId);
    String batterLine(String? id, bool onStrike) {
      if (id == null) return '-';
      final b = inn.batters[id];
      return '${match.nameOf(id)}${onStrike ? ' *' : ''}  ${b?.runs ?? 0} (${b?.balls ?? 0})';
    }

    final bowlerLine = bowler == null ? null : inn.bowlers[bowler];
    final need = state.runsNeeded;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(team.shortName, style: text.titleMedium),
              const SizedBox(width: 12),
              Text('${inn.runs}/${inn.wickets}', style: text.displaySmall),
              const SizedBox(width: 12),
              Text(
                '(${oversText(inn.legalBalls, match.ballsPerOver)}/${state.currentOvers})',
                style: text.titleMedium,
              ),
              if (MatchSnapshot.inningsLabel(inn.index).isNotEmpty) ...[
                const SizedBox(width: 12),
                Chip(
                  label: Text(tr(MatchSnapshot.inningsLabel(inn.index))),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ],
          ),
          if (inn.index == 1 && state.config.isRevised)
            Text(
              '${tr('Revised target')}: ${state.target} '
              '(${state.currentOvers} ${tr('overs')})',
            ),
          if (need != null && !state.isComplete)
            Text(
              '${tr('Need')} $need from ${state.ballsRemaining} balls · RRR ${state.requiredRunRate?.toStringAsFixed(2) ?? '-'}',
            )
          else
            Text('CRR ${state.currentRunRate.toStringAsFixed(2)}'),
          const SizedBox(height: 8),
          Text(batterLine(striker, true)),
          Text(batterLine(nonStriker, false)),
          if (bowler != null)
            Text(
              '${match.nameOf(bowler!)}  ${bowlerLine?.wickets ?? 0}-${bowlerLine?.runs ?? 0} '
              '(${oversText(bowlerLine?.legalBalls ?? 0, match.ballsPerOver)})',
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              Text('${tr('This over')}:'),
              for (final b in inn.thisOver)
                CircleAvatar(
                  radius: 14,
                  backgroundColor: b.contains('W') && !b.contains('Wd')
                      ? Colors.red
                      : b == '4'
                      ? Colors.blue
                      : b == '6'
                      ? Colors.purple
                      : Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Text(
                    b,
                    style: TextStyle(
                      fontSize: b.length > 2 ? 9 : 12,
                      color:
                          b == '4' ||
                              b == '6' ||
                              (b.contains('W') && !b.contains('Wd'))
                          ? Colors.white
                          : null,
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayerChooser extends StatelessWidget {
  const _PlayerChooser({
    required this.title,
    required this.players,
    required this.names,
    required this.onPick,
    this.subtitle,
  });

  final String title;
  final List<String> players;
  final Map<String, String> names;
  final ValueChanged<String> onPick;
  final String? Function(String id)? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
        Expanded(
          child: players.isEmpty
              ? const EmptyState('No players available')
              : ListView(
                  children: [
                    for (final id in players)
                      ListTile(
                        leading: const Icon(Icons.person),
                        title: Text(names[id] ?? 'Player'),
                        subtitle: subtitle?.call(id) == null
                            ? null
                            : Text(subtitle!(id)!),
                        onTap: () => onPick(id),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ScoringPad extends StatelessWidget {
  const _ScoringPad({
    required this.enabled,
    required this.onRuns,
    required this.onExtra,
    required this.onWicket,
    required this.onSwap,
    required this.onRetire,
    required this.onChangeBowler,
    required this.forceBowlerPicker,
  });

  final bool enabled;
  final ValueChanged<int> onRuns;
  final ValueChanged<ExtraType> onExtra;
  final VoidCallback onWicket;
  final VoidCallback? onSwap;
  final VoidCallback onRetire;
  final VoidCallback? onChangeBowler;
  final Widget? forceBowlerPicker;

  @override
  Widget build(BuildContext context) {
    if (forceBowlerPicker != null) return forceBowlerPicker!;
    Widget key(String label, VoidCallback onTap, {Color? color, Color? fg}) =>
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: fg,
                minimumSize: const Size.fromHeight(64),
                textStyle: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: enabled ? onTap : null,
              child: Text(label),
            ),
          ),
        );
    final tonal = Theme.of(context).colorScheme.secondaryContainer;
    final onTonal = Theme.of(context).colorScheme.onSecondaryContainer;
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Row(
            children: [
              key('0', () => onRuns(0)),
              key('1', () => onRuns(1)),
              key('2', () => onRuns(2)),
              key('3', () => onRuns(3)),
            ],
          ),
          Row(
            children: [
              key('4', () => onRuns(4), color: Colors.blue),
              key('6', () => onRuns(6), color: Colors.purple),
              key('5', () => onRuns(5)),
              key('W', onWicket, color: Colors.red),
            ],
          ),
          Row(
            children: [
              key(
                'Wd',
                () => onExtra(ExtraType.wide),
                color: tonal,
                fg: onTonal,
              ),
              key(
                'Nb',
                () => onExtra(ExtraType.noBall),
                color: tonal,
                fg: onTonal,
              ),
              key('B', () => onExtra(ExtraType.bye), color: tonal, fg: onTonal),
              key(
                'Lb',
                () => onExtra(ExtraType.legBye),
                color: tonal,
                fg: onTonal,
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: enabled ? onSwap : null,
                  icon: const Icon(Icons.swap_vert),
                  label: Text(tr('Swap strike')),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: enabled ? onChangeBowler : null,
                  icon: const Icon(Icons.sports_baseball),
                  label: Text(tr('Change bowler')),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  onPressed: enabled ? onRetire : null,
                  icon: const Icon(Icons.healing),
                  label: Text(tr('Retire')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WicketInput {
  const _WicketInput(this.wicket, this.extra, this.runs);

  final Wicket wicket;
  final ExtraType extra;
  final int runs;
}

class _WicketDialog extends StatefulWidget {
  const _WicketDialog({
    required this.match,
    required this.striker,
    required this.nonStriker,
    required this.bowlingXi,
  });

  final CricketMatch match;
  final String striker;
  final String? nonStriker;
  final List<String> bowlingXi;

  @override
  State<_WicketDialog> createState() => _WicketDialogState();
}

class _WicketDialogState extends State<_WicketDialog> {
  WicketKind _kind = WicketKind.bowled;
  late String _out = widget.striker;
  String? _fielder;
  ExtraType _extra = ExtraType.none;
  int _runs = 0;

  bool get _needsFielder =>
      _kind == WicketKind.caught ||
      _kind == WicketKind.stumped ||
      _kind == WicketKind.runOut;

  List<WicketKind> get _allowedKinds => switch (_extra) {
    ExtraType.noBall => [WicketKind.runOut],
    ExtraType.wide => [WicketKind.stumped, WicketKind.runOut],
    _ => WicketKind.values.where((k) => !k.isRetirement).toList(),
  };

  @override
  Widget build(BuildContext context) {
    final names = widget.match.playerNames;
    if (!_allowedKinds.contains(_kind)) _kind = _allowedKinds.first;
    final canChooseWho =
        _kind == WicketKind.runOut && widget.nonStriker != null;
    if (!canChooseWho) _out = widget.striker;
    return AlertDialog(
      title: Text(tr('How out?')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<ExtraType>(
              segments: const [
                ButtonSegment(value: ExtraType.none, label: Text('Legal')),
                ButtonSegment(value: ExtraType.wide, label: Text('Wd')),
                ButtonSegment(value: ExtraType.noBall, label: Text('Nb')),
              ],
              selected: {_extra},
              onSelectionChanged: (s) => setState(() => _extra = s.first),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final k in _allowedKinds)
                  ChoiceChip(
                    label: Text(k.label),
                    selected: _kind == k,
                    onSelected: (_) => setState(() => _kind = k),
                  ),
              ],
            ),
            if (canChooseWho) ...[
              const SizedBox(height: 12),
              Text(tr('Who is out?')),
              RadioGroup<String>(
                groupValue: _out,
                onChanged: (v) => setState(() => _out = v!),
                child: Column(
                  children: [
                    for (final id in [widget.striker, widget.nonStriker!])
                      RadioListTile<String>(
                        dense: true,
                        value: id,
                        title: Text(names[id] ?? 'Player'),
                      ),
                  ],
                ),
              ),
            ],
            if (_needsFielder) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _fielder,
                decoration: InputDecoration(labelText: tr('Fielder')),
                items: [
                  for (final id in widget.bowlingXi)
                    DropdownMenuItem(
                      value: id,
                      child: Text(names[id] ?? 'Player'),
                    ),
                  DropdownMenuItem(
                    value: substituteFielderId,
                    child: Text(tr('Substitute fielder')),
                  ),
                ],
                onChanged: (v) => setState(() => _fielder = v),
              ),
            ],
            if (_kind == WicketKind.runOut || _extra != ExtraType.none) ...[
              const SizedBox(height: 12),
              Text(
                _extra == ExtraType.wide ? 'Extra runs ran' : 'Runs completed',
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final r in [0, 1, 2, 3])
                    ChoiceChip(
                      label: Text('$r'),
                      selected: _runs == r,
                      onSelected: (_) => setState(() => _runs = r),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _WicketInput(
              Wicket(kind: _kind, playerOutId: _out, fielderId: _fielder),
              _extra,
              _kind == WicketKind.runOut || _extra != ExtraType.none
                  ? _runs
                  : 0,
            ),
          ),
          child: Text(tr('Out')),
        ),
      ],
    );
  }
}
