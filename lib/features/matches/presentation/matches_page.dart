import 'package:cricket_app/core/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'package:cricket_app/features/matches/application/match_providers.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/matches/presentation/match_page.dart';
import 'package:cricket_app/features/matches/presentation/quick_match_page.dart';
import 'package:cricket_app/features/teams/presentation/teams_page.dart';

class MatchesPage extends StatelessWidget {
  const MatchesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Matches')),
        actions: [
          TextButton.icon(
            onPressed: () => joinWithCode(context),
            icon: const Icon(Icons.pin),
            label: Text(tr('Join with code')),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _chooseNewMatch(context),
        icon: const Icon(Icons.add),
        label: Text(tr('New match')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 88),
        children: [
          SectionTitle(tr('Live now')),
          _MatchList(provider: liveMatchesProvider, emptyText: '-'),
          SectionTitle(tr('My matches')),
          _MatchList(provider: myMatchesProvider, emptyText: tr('New match')),
        ],
      ),
    );
  }
}

/// Quick match (typed-in teams) or a match between saved teams.
Future<void> _chooseNewMatch(BuildContext context) async {
  final quick = await showModalBottomSheet<bool>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.flash_on),
            title: Text(tr('Quick match')),
            subtitle: Text(tr('Type two team names and start scoring')),
            onTap: () => Navigator.pop(ctx, true),
          ),
          ListTile(
            leading: const Icon(Icons.groups),
            title: Text(tr('With saved teams')),
            subtitle: Text(tr('Career stats for every player')),
            onTap: () => Navigator.pop(ctx, false),
          ),
        ],
      ),
    ),
  );
  if (quick == null || !context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => quick ? const QuickMatchPage() : const NewMatchPage(),
    ),
  );
}

class _MatchList extends ConsumerWidget {
  const _MatchList({required this.provider, required this.emptyText});

  final ProviderListenable<AsyncValue<List<CricketMatch>>> provider;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(provider);
    return Builder(
      builder: (context) {
        if (value.hasError && !value.hasValue) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(value.error.toString()),
          );
        }
        if (!value.hasValue) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: LinearProgressIndicator(),
          );
        }
        final list = value.requireValue;
        if (list.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(emptyText),
          );
        }
        return Column(children: [for (final m in list) MatchTile(match: m)]);
      },
    );
  }
}

class MatchTile extends StatelessWidget {
  const MatchTile({super.key, required this.match});

  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final live = match.live;
    final subtitle = switch (match.status) {
      MatchStatus.live when live.isNotEmpty =>
        '${live['battingTeam']} ${live['runs']}/${live['wickets']} '
            '(${live['overs']}) · ${live['status'] ?? ''}',
      MatchStatus.live => 'Live',
      MatchStatus.completed || MatchStatus.abandoned => match.resultText,
      MatchStatus.scheduled => [
        if (match.group != null) '${tr('Group')} ${match.group}',
        if (match.round != null) 'Round ${match.round}',
        '${match.overs} ${tr('Overs')}',
        if (match.ground.isNotEmpty) match.ground,
      ].join(' · '),
    };
    return ListTile(
      leading: match.status == MatchStatus.live
          ? const Icon(Icons.circle, color: Colors.red, size: 14)
          : const Icon(Icons.sports_cricket),
      title: Text(match.title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MatchPage(matchId: match.id)),
      ),
    );
  }
}

Future<void> joinWithCode(BuildContext context) async {
  final controller = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Join with code')),
      content: TextField(
        controller: controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 6,
        style: const TextStyle(fontSize: 28, letterSpacing: 8),
        decoration: InputDecoration(labelText: tr('Match code')),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
          child: Text(tr('Join')),
        ),
      ],
    ),
  );
  controller.dispose();
  if (code == null || code.length != 6 || !context.mounted) return;
  final match = await context.read(matchRepositoryProvider).findByCode(code);
  if (!context.mounted) return;
  if (match == null) {
    showMessage(context, 'No running match with code $code');
    return;
  }
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => MatchPage(matchId: match.id, askRole: true),
    ),
  );
}

/// Pick two teams and the match settings.
class NewMatchPage extends StatefulWidget {
  const NewMatchPage({super.key, this.tournament});

  final Tournament? tournament;

  @override
  State<NewMatchPage> createState() => _NewMatchPageState();
}

class _NewMatchPageState extends State<NewMatchPage> {
  Team? _teamA;
  Team? _teamB;
  late int _overs = widget.tournament?.overs ?? 10;
  late int _players = widget.tournament?.playersPerSide ?? 11;
  final _ground = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ground.dispose();
    super.dispose();
  }

  Future<void> _pickTeam(bool first) async {
    final team = await showModalBottomSheet<Team>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _TeamPickerSheet(),
    );
    if (team == null) return;
    setState(() => first ? _teamA = team : _teamB = team);
  }

  Future<void> _create() async {
    final a = _teamA;
    final b = _teamB;
    if (a == null || b == null || a.id == b.id) {
      showMessage(context, 'Pick two different teams');
      return;
    }
    setState(() => _busy = true);
    CricketMatch? match;
    await runSafely(context, () async {
      match = await context
          .read(matchRepositoryProvider)
          .createMatch(
            teamA: a,
            teamB: b,
            overs: _overs,
            playersPerSide: _players,
            ground: _ground.text.trim(),
            tournament: widget.tournament,
          );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (match != null) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => MatchPage(matchId: match!.id)),
      );
    }
  }

  Widget _teamButton(Team? team, bool first) => Expanded(
    child: OutlinedButton(
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(96)),
      onPressed: () => _pickTeam(first),
      child: team == null
          ? Text(first ? 'Team A' : 'Team B')
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TeamBadge(shortName: team.shortName, color: team.colorValue),
                const SizedBox(height: 6),
                Text(team.name, textAlign: TextAlign.center),
              ],
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('New match'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              _teamButton(_teamA, true),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text('vs'),
              ),
              _teamButton(_teamB, false),
            ],
          ),
          const SizedBox(height: 24),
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
            max: 11,
            onChanged: (v) => setState(() => _players = v),
          ),
          TextField(
            controller: _ground,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Ground')),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _create,
            child: Text(tr('New match')),
          ),
        ],
      ),
    );
  }
}

/// A label with - and + buttons, for overs and players.
class NumberRow extends StatelessWidget {
  const NumberRow({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          onPressed: value > min ? () => onChanged(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          onPressed: value < max ? () => onChanged(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

/// Pick one of my teams, search all teams, or create a new one.
class _TeamPickerSheet extends StatefulWidget {
  const _TeamPickerSheet();

  @override
  State<_TeamPickerSheet> createState() => _TeamPickerSheetState();
}

class _TeamPickerSheetState extends State<_TeamPickerSheet> {
  final _query = TextEditingController();
  List<Team>? _results;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final r = await context
        .read(teamRepositoryProvider)
        .searchTeams(_query.text);
    if (mounted) setState(() => _results = r);
  }

  Widget _tile(Team t) => ListTile(
    leading: TeamBadge(shortName: t.shortName, color: t.colorValue),
    title: Text(t.name),
    subtitle: Text(t.city),
    onTap: () => Navigator.pop(context, t),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _search(),
                decoration: InputDecoration(
                  labelText: tr('Team name'),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.search),
                    onPressed: _search,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _results != null
                  ? ListView(children: [for (final t in _results!) _tile(t)])
                  : StreamBuilder<List<Team>>(
                      stream: context.read(teamRepositoryProvider).myTeams(),
                      builder: (context, snap) => ListView(
                        children: [
                          ListTile(
                            leading: const Icon(Icons.add),
                            title: Text(tr('New team')),
                            onTap: () async {
                              final team = await createTeamFlow(
                                context,
                                open: false,
                              );
                              if (team != null && context.mounted) {
                                Navigator.pop(context, team);
                              }
                            },
                          ),
                          for (final t in snap.data ?? const <Team>[]) _tile(t),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
