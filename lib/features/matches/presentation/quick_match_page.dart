import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/matches/domain/quick_match.dart';
import 'package:cricket_app/features/matches/presentation/match_setup_page.dart';
import 'package:cricket_app/features/matches/presentation/matches_page.dart';
import 'package:cricket_app/features/matches/presentation/scoring_page.dart';

/// Start scoring in under a minute: type two team names, optionally the
/// players, do the toss and go. Nothing needs to be saved first.
class QuickMatchPage extends StatefulWidget {
  const QuickMatchPage({super.key});

  @override
  State<QuickMatchPage> createState() => _QuickMatchPageState();
}

class _QuickMatchPageState extends State<QuickMatchPage> {
  final _teamA = TextEditingController();
  final _teamB = TextEditingController();
  final _playersA = TextEditingController();
  final _playersB = TextEditingController();
  final _ground = TextEditingController();
  int _overs = 6;
  int _players = 6;
  bool _teamAWonToss = true;
  String _decision = 'bat';
  MatchRules _rules = const MatchRules();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_teamA, _teamB, _playersA, _playersB, _ground]) {
      c.dispose();
    }
    super.dispose();
  }

  String _name(TextEditingController c, String fallback) =>
      c.text.trim().isEmpty ? fallback : c.text.trim();

  Future<void> _start() async {
    final nameA = _name(_teamA, 'Team A');
    final nameB = _name(_teamB, 'Team B');
    if (nameA.toLowerCase() == nameB.toLowerCase()) {
      showMessage(context, 'Give the two teams different names');
      return;
    }
    setState(() => _busy = true);
    final matches = context.read(matchRepositoryProvider);
    String? matchId;
    await runSafely(context, () async {
      matchId = await matches.createQuickMatch(
        teamAName: nameA,
        teamBName: nameB,
        playersA: QuickMatch.playerNames(
          _playersA.text,
          QuickMatch.shortName(nameA),
          _players,
        ),
        playersB: QuickMatch.playerNames(
          _playersB.text,
          QuickMatch.shortName(nameB),
          _players,
        ),
        overs: _overs,
        teamAWonToss: _teamAWonToss,
        tossDecision: _decision,
        ground: _ground.text.trim(),
        rules: _rules,
      );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    final id = matchId;
    if (id != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ScoringPage(matchId: id)),
      );
    }
  }

  Widget _team(
    String label,
    TextEditingController name,
    TextEditingController players,
  ) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: label),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: players,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: tr('Player names (optional)'),
                helperText: tr('One per line or separated by commas'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nameA = _name(_teamA, 'Team A');
    final nameB = _name(_teamB, 'Team B');
    return Scaffold(
      appBar: AppBar(title: Text(tr('Quick match'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tr(
              'No saved teams needed. Quick matches do not count towards career stats.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _team(tr('Team A'), _teamA, _playersA),
          _team(tr('Team B'), _teamB, _playersB),
          const SizedBox(height: 8),
          NumberRow(
            label: tr('Overs per side'),
            value: _overs,
            min: 1,
            max: 50,
            onChanged: (v) => setState(() => _overs = v),
          ),
          NumberRow(
            label: tr('Players'),
            value: _players,
            min: 2,
            max: QuickMatch.maxPlayers,
            onChanged: (v) => setState(() => _players = v),
          ),
          TextField(
            controller: _ground,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Ground')),
          ),
          SectionTitle(tr('Toss won by')),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(nameA)),
              ButtonSegment(value: false, label: Text(nameB)),
            ],
            selected: {_teamAWonToss},
            onSelectionChanged: (s) => setState(() => _teamAWonToss = s.first),
          ),
          SectionTitle(tr('Chose to')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'bat', label: Text(tr('Bat'))),
              ButtonSegment(value: 'bowl', label: Text(tr('Bowl'))),
            ],
            selected: {_decision},
            onSelectionChanged: (s) => setState(() => _decision = s.first),
          ),
          const SizedBox(height: 8),
          MatchRulesCard(
            rules: _rules,
            onChanged: (r) => setState(() => _rules = r),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: Text(tr('Start scoring')),
          ),
        ],
      ),
    );
  }
}
