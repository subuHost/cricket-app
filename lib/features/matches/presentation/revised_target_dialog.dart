import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/matches/domain/match_scoring.dart';

/// What the scorer chose in [RevisedTargetDialog]. Both null clears it.
class RevisedTargetChoice {
  const RevisedTargetChoice(this.overs, this.target);

  final int? overs;
  final int? target;
}

/// Lets the scorer cut the chase's overs (rain, bad light, time) and set
/// the target. The suggested target comes from our own par model, not the
/// licensed DLS tables, so the scorer can type any target.
class RevisedTargetDialog extends StatefulWidget {
  const RevisedTargetDialog({
    super.key,
    required this.match,
    required this.state,
  });

  final CricketMatch match;
  final MatchState state;

  @override
  State<RevisedTargetDialog> createState() => _RevisedTargetDialogState();
}

class _RevisedTargetDialogState extends State<RevisedTargetDialog> {
  late final _overs = TextEditingController(
    text: '${widget.match.revisedOvers ?? widget.match.overs}',
  );
  late final _target = TextEditingController(
    text: '${widget.state.targetFor(1) ?? widget.state.nextTarget ?? ''}',
  );

  /// Overs already bowled in the chase (rounded up): the least it can be.
  int get _minOvers {
    final s = widget.state;
    if (s.innings.length < 2) return 1;
    final bpo = widget.match.ballsPerOver;
    final balls = s.innings[1].legalBalls;
    return balls == 0 ? 1 : (balls + bpo - 1) ~/ bpo;
  }

  int? get _oversValue => int.tryParse(_overs.text.trim());

  String? get _oversError {
    final o = _oversValue;
    if (o == null) return tr('Enter overs');
    if (o < _minOvers || o > widget.match.overs) {
      return '${tr('Between')} $_minOvers ${tr('and')} ${widget.match.overs}';
    }
    return null;
  }

  int? get _targetValue {
    final t = int.tryParse(_target.text.trim());
    return t == null || t < 1 ? null : t;
  }

  /// Fills in the suggested target for valid overs (and redraws either way,
  /// so an overs error shows straight away).
  void _suggest() {
    setState(() {
      final o = _oversValue;
      if (o == null || _oversError != null) return;
      _target.text = '${MatchScoring.parTarget(widget.match, widget.state, o)}';
    });
  }

  @override
  void dispose() {
    _overs.dispose();
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.match;
    final first = widget.state.innings[0];
    final hint = Theme.of(context).textTheme.bodySmall;
    return AlertDialog(
      title: Text(tr('Revised target')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${m.team(first.battingTeamId).name}: ${first.runs}/${first.wickets} '
              '(${m.overs} ${tr('overs')})',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _overs,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: tr('Overs for the chase'),
                errorText: _oversError,
              ),
              onChanged: (_) => _suggest(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _target,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: tr('Target'),
                errorText: _targetValue == null ? tr('Enter a target') : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _oversError == null ? _suggest : null,
                icon: const Icon(Icons.calculate),
                label: Text(tr('Suggest target')),
              ),
            ),
            Text(
              tr(
                'The suggested target is an estimate based on overs and '
                'wickets left, not official DLS. You can change it.',
              ),
              style: hint,
            ),
          ],
        ),
      ),
      actions: [
        if (m.revisedOvers != null || m.revisedTarget != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const RevisedTargetChoice(null, null)),
            child: Text(tr('Remove')),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: _oversError != null || _targetValue == null
              ? null
              : () {
                  final o = _oversValue!;
                  Navigator.pop(
                    context,
                    RevisedTargetChoice(o == m.overs ? null : o, _targetValue),
                  );
                },
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}
