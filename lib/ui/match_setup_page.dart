import 'package:material_ui/material_ui.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/auth_service.dart';
import '../services/repository.dart';
import 'common.dart';
import 'scoring_page.dart';
import 'teams_page.dart';

/// Toss and playing XI, then the match goes live.
class MatchSetupPage extends StatefulWidget {
  const MatchSetupPage({super.key, required this.match});

  final CricketMatch match;

  @override
  State<MatchSetupPage> createState() => _MatchSetupPageState();
}

class _MatchSetupPageState extends State<MatchSetupPage> {
  final _repo = Repository.instance;
  late String _tossWinner = widget.match.teamA.id;
  String _decision = 'bat';
  final Map<String, Team> _teams = {};
  final Map<String, List<Player>> _squads = {};
  final Map<String, Set<String>> _selected = {};
  bool _loading = true;
  bool _busy = false;

  CricketMatch get m => widget.match;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final teams = await _repo.teamsByIds([m.teamA.id, m.teamB.id]);
    for (final t in teams) {
      _teams[t.id] = t;
      final squad = await _repo.playersByIds(t.playerIds);
      _squads[t.id] = squad;
      _selected[t.id] = squad.take(m.playersPerSide).map((p) => p.id).toSet();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _addPlayer(String teamId) async {
    final team = _teams[teamId];
    if (team == null) return;
    final player = await pickOrCreatePlayer(context, exclude: team.playerIds);
    if (player == null || !mounted) return;
    // Only the team's owner can change its squad; others just add the
    // player to this match's XI.
    if (team.ownerId == AuthService.instance.uid) {
      team.playerIds.add(player.id);
      await runSafely(context, () => _repo.saveTeam(team));
    }
    if (!mounted) return;
    setState(() {
      _squads[teamId] = [...?_squads[teamId], player];
      _selected[teamId]!.add(player.id);
    });
  }

  Future<void> _start() async {
    final xiA = _squads[m.teamA.id]!
        .where((p) => _selected[m.teamA.id]!.contains(p.id))
        .toList();
    final xiB = _squads[m.teamB.id]!
        .where((p) => _selected[m.teamB.id]!.contains(p.id))
        .toList();
    if (xiA.length < 2 || xiB.length < 2) {
      showMessage(context, 'Each team needs at least 2 players');
      return;
    }
    setState(() => _busy = true);
    final ok = await runSafely(
      context,
      () => _repo.startMatch(
        m,
        tossWinnerId: _tossWinner,
        tossDecision: _decision,
        xiA: xiA,
        xiB: xiB,
      ),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ScoringPage(matchId: m.id)),
      );
    }
  }

  Widget _squad(TeamRef team) {
    final squad = _squads[team.id] ?? const [];
    final selected = _selected[team.id] ?? <String>{};
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text('${team.name} · ${tr('Playing XI')}'),
            subtitle: Text('${selected.length} selected'),
            trailing: TextButton.icon(
              onPressed: () => _addPlayer(team.id),
              icon: const Icon(Icons.person_add),
              label: Text(tr('Add player')),
            ),
          ),
          for (final p in squad)
            CheckboxListTile(
              dense: true,
              value: selected.contains(p.id),
              title: Text(p.name),
              subtitle: Text(roleLabel(p.role)),
              onChanged: (v) => setState(
                () => v == true ? selected.add(p.id) : selected.remove(p.id),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Start match'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 100),
              children: [
                SectionTitle(tr('Toss won by')),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: m.teamA.id, label: Text(m.teamA.name)),
                      ButtonSegment(value: m.teamB.id, label: Text(m.teamB.name)),
                    ],
                    selected: {_tossWinner},
                    onSelectionChanged: (s) => setState(() => _tossWinner = s.first),
                  ),
                ),
                SectionTitle(tr('Chose to')),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'bat', label: Text(tr('Bat'))),
                      ButtonSegment(value: 'bowl', label: Text(tr('Bowl'))),
                    ],
                    selected: {_decision},
                    onSelectionChanged: (s) => setState(() => _decision = s.first),
                  ),
                ),
                const SizedBox(height: 8),
                _squad(m.teamA),
                _squad(m.teamB),
              ],
            ),
      floatingActionButton: _loading
          ? null
          : FloatingActionButton.extended(
              onPressed: _busy ? null : _start,
              icon: const Icon(Icons.play_arrow),
              label: Text(tr('Start match')),
            ),
    );
  }
}
