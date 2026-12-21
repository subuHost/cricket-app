import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// Every ball of the match, newest first. The scorer taps a ball to fix it:
/// runs, extras, wicket, or the wrong batter or bowler.
class BallHistoryPage extends StatelessWidget {
  const BallHistoryPage({super.key, required this.match, required this.balls});

  final CricketMatch match;
  final List<Ball> balls;

  /// "over.ball" for each ball, counting only balls that count in the over.
  static Map<int, String> overLabels(List<Ball> balls, int ballsPerOver) {
    final labels = <int, String>{};
    final legalByInnings = <int, int>{};
    for (final b in [...balls]..sort((a, c) => a.seq.compareTo(c.seq))) {
      final legal = legalByInnings[b.innings] ?? 0;
      final shown = b.isLegal ? legal + 1 : legal;
      final over = (shown == 0 ? 0 : shown - 1) ~/ ballsPerOver;
      final ball = shown == 0 ? 0 : (shown - 1) % ballsPerOver + 1;
      labels[b.seq] = '$over.$ball';
      legalByInnings[b.innings] = shown;
    }
    return labels;
  }

  static int overOf(String label) => int.parse(label.split('.').first);

  @override
  Widget build(BuildContext context) {
    final labels = overLabels(balls, match.ballsPerOver);
    final newestFirst = [...balls]..sort((a, b) => b.seq.compareTo(a.seq));
    return Scaffold(
      appBar: AppBar(title: Text(tr('Edit balls'))),
      body: newestFirst.isEmpty
          ? EmptyState(tr('No balls yet'))
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    tr(
                      'Tap a ball to fix runs, extras, a wicket or a wrong player.',
                    ),
                  ),
                ),
                for (final b in newestFirst)
                  ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        b.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    title: Text(
                      b.isEvent
                          ? '${match.nameOf(b.wicket!.playerOutId)} ${b.wicket!.kind.label.toLowerCase()}'
                          : '${match.nameOf(b.bowlerId)} to ${match.nameOf(b.strikerId)}',
                    ),
                    subtitle: Text(
                      '${b.innings == 0 ? '1st' : '2nd'} innings · ${tr('Over')} ${labels[b.seq]}',
                    ),
                    trailing: const Icon(Icons.edit),
                    onTap: () async {
                      final done = await showDialog<bool>(
                        context: context,
                        builder: (_) => _EditBallDialog(
                          match: match,
                          balls: balls,
                          ball: b,
                          labels: labels,
                        ),
                      );
                      if (done == true && context.mounted) {
                        Navigator.pop(context);
                      }
                    },
                  ),
              ],
            ),
    );
  }
}

class _EditBallDialog extends StatefulWidget {
  const _EditBallDialog({
    required this.match,
    required this.balls,
    required this.ball,
    required this.labels,
  });

  final CricketMatch match;
  final List<Ball> balls;
  final Ball ball;
  final Map<int, String> labels;

  @override
  State<_EditBallDialog> createState() => _EditBallDialogState();
}

class _EditBallDialogState extends State<_EditBallDialog> {
  late final Ball b = widget.ball;
  late String _striker = b.strikerId;
  late String _nonStriker = b.nonStrikerId;
  late String _bowler = b.bowlerId;
  late ExtraType _extra = b.extra;
  late int _runs = b.extra == ExtraType.none || b.extra == ExtraType.noBall
      ? b.batRuns
      : b.extraRuns;
  late bool _isWicket = b.wicket != null;
  late WicketKind _kind = b.wicket?.kind ?? WicketKind.bowled;
  late String _out = b.wicket?.playerOutId ?? b.strikerId;
  late String? _fielder = b.wicket?.fielderId;
  bool _wholeOver = false;
  bool _busy = false;

  CricketMatch get m => widget.match;

  String get _battingTeam {
    final first = m.battingFirstTeamId ?? m.teamA.id;
    final second = first == m.teamA.id ? m.teamB.id : m.teamA.id;
    return b.innings == 0 ? first : second;
  }

  String get _bowlingTeam =>
      _battingTeam == m.teamA.id ? m.teamB.id : m.teamA.id;

  Widget _playerDrop(
    String label,
    String value,
    List<String> ids,
    ValueChanged<String> set,
  ) {
    final options = {...ids, if (value.isNotEmpty) value}.toList();
    return DropdownButtonFormField<String>(
      initialValue: value.isEmpty ? null : value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final id in options)
          DropdownMenuItem(value: id, child: Text(m.nameOf(id))),
      ],
      onChanged: (v) => setState(() => set(v!)),
    );
  }

  Future<void> _save({bool delete = false}) async {
    setState(() => _busy = true);
    try {
      if (delete) {
        final rest = widget.balls.where((x) => x.seq != b.seq).toList();
        final state = MatchScoring.afterRemoving(m, b, rest);
        await context
            .read(matchRepositoryProvider)
            .undoBall(m, b, MatchScoring.snapshotFor(m, state));
      } else {
        final isWd = _extra == ExtraType.wide;
        final isNb = _extra == ExtraType.noBall;
        final changedType = _extra != b.extra;
        final edited = b.copyWith(
          strikerId: _striker,
          nonStrikerId: _nonStriker,
          bowlerId: _bowler,
          extra: _extra,
          batRuns: _extra == ExtraType.none || isNb ? _runs : 0,
          extraRuns: _extra == ExtraType.none || isNb ? 0 : _runs,
          clearWicket: !_isWicket,
          wicket: _isWicket
              ? Wicket(
                  kind: _kind,
                  playerOutId: _out,
                  fielderId: _needsFielder ? _fielder : null,
                )
              : null,
          // A ball changed into a wide or no-ball takes this match's rules.
          penalty: changedType && (isWd || isNb)
              ? (isWd ? m.rules.wideRuns : m.rules.noBallRuns)
              : null,
          countsAsBall: changedType
              ? (isWd
                    ? m.rules.wideCountsAsBall
                    : isNb
                    ? m.rules.noBallCountsAsBall
                    : false)
              : null,
        );
        final changed = <Ball>[edited];
        if (_wholeOver && _bowler != b.bowlerId) {
          final over = BallHistoryPage.overOf(widget.labels[b.seq]!);
          for (final x in widget.balls) {
            if (x.seq == b.seq || x.innings != b.innings || x.isEvent) continue;
            if (BallHistoryPage.overOf(widget.labels[x.seq]!) == over &&
                x.bowlerId == b.bowlerId) {
              changed.add(x.copyWith(bowlerId: _bowler));
            }
          }
        }
        final bySeq = {for (final x in changed) x.seq: x};
        final all = [for (final x in widget.balls) bySeq[x.seq] ?? x];
        final state = MatchScoring.stateFor(m, all);
        await context
            .read(matchRepositoryProvider)
            .editBalls(m, changed, MatchScoring.snapshotFor(m, state));
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, e.toString());
      }
    }
  }

  bool get _needsFielder =>
      _kind == WicketKind.caught ||
      _kind == WicketKind.stumped ||
      _kind == WicketKind.runOut;

  @override
  Widget build(BuildContext context) {
    final title = '${tr('Over')} ${widget.labels[b.seq]}';
    if (b.isEvent) {
      return AlertDialog(
        title: Text(title),
        content: Text(
          '${m.nameOf(b.wicket!.playerOutId)}: ${b.wicket!.kind.label}. '
          '${tr('Delete this entry if it was a mistake.')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: _busy ? null : () => _save(delete: true),
            child: Text(tr('Delete')),
          ),
        ],
      );
    }
    final battingXi = m.xiOf(_battingTeam);
    final bowlingXi = m.xiOf(_bowlingTeam);
    final runOptions = _extra == ExtraType.bye || _extra == ExtraType.legBye
        ? [1, 2, 3, 4]
        : [0, 1, 2, 3, 4, 5, 6];
    if (!runOptions.contains(_runs)) _runs = runOptions.first;
    final wicketKinds = WicketKind.values
        .where((k) => !k.isRetirement)
        .toList();
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _playerDrop(
              tr('Striker'),
              _striker,
              battingXi,
              (v) => _striker = v,
            ),
            if (_nonStriker.isNotEmpty)
              _playerDrop(
                tr('Non-striker'),
                _nonStriker,
                battingXi,
                (v) => _nonStriker = v,
              ),
            _playerDrop(tr('Bowler'), _bowler, bowlingXi, (v) => _bowler = v),
            if (_bowler != b.bowlerId)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _wholeOver,
                onChanged: (v) => setState(() => _wholeOver = v ?? false),
                title: Text(tr('Change bowler for the whole over')),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              children: [
                for (final (type, label) in [
                  (ExtraType.none, 'Runs'),
                  (ExtraType.wide, 'Wd'),
                  (ExtraType.noBall, 'Nb'),
                  (ExtraType.bye, 'B'),
                  (ExtraType.legBye, 'Lb'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _extra == type,
                    onSelected: (_) => setState(() => _extra = type),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(switch (_extra) {
              ExtraType.none => tr('Runs off the bat'),
              ExtraType.noBall => tr('Runs off the bat'),
              ExtraType.wide => tr('Extra runs ran'),
              _ => tr('Runs'),
            }),
            Wrap(
              spacing: 6,
              children: [
                for (final r in runOptions)
                  ChoiceChip(
                    label: Text('$r'),
                    selected: _runs == r,
                    onSelected: (_) => setState(() => _runs = r),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Wicket')),
              value: _isWicket,
              onChanged: (v) => setState(() => _isWicket = v),
            ),
            if (_isWicket) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final k in wicketKinds)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = k),
                    ),
                ],
              ),
              _playerDrop(tr('Who is out?'), _out, [
                _striker,
                if (_nonStriker.isNotEmpty) _nonStriker,
              ], (v) => _out = v),
              if (_needsFielder)
                DropdownButtonFormField<String>(
                  initialValue: _fielder,
                  decoration: InputDecoration(labelText: tr('Fielder')),
                  items: [
                    for (final id in bowlingXi)
                      DropdownMenuItem(value: id, child: Text(m.nameOf(id))),
                    DropdownMenuItem(
                      value: substituteFielderId,
                      child: Text(tr('Substitute fielder')),
                    ),
                  ],
                  onChanged: (v) => setState(() => _fielder = v),
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => _save(delete: true),
          child: Text(tr('Delete'), style: const TextStyle(color: Colors.red)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save'))),
      ],
    );
  }
}
