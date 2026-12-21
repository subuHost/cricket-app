import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/matches/presentation/matches_page.dart';
import 'package:cricket_app/features/teams/application/team_providers.dart';
import 'package:cricket_app/features/tournaments/application/tournament_providers.dart';
import 'package:cricket_app/features/tournaments/domain/tournament_stages.dart';

/// Translated name of a knockout round.
String knockoutRoundName(int round, int totalRounds) {
  final name = Knockout.roundName(round, totalRounds);
  if (name.startsWith('Round of ')) {
    return '${tr('Round of')} ${name.substring(9)}';
  }
  return tr(name);
}

/// Names of every team seen in the tournament's matches.
Map<String, String> teamNamesFrom(List<CricketMatch> matches) => {
  for (final m in matches) ...{
    m.teamA.id: m.teamA.name,
    m.teamB.id: m.teamB.name,
  },
};

// ---------------------------------------------------------------------------
// Stage setup
// ---------------------------------------------------------------------------

typedef StageSetup = ({int groups, int qualifiers, bool shuffle});

/// Asks how to run the first stage: groups and how many go through.
class StageSetupDialog extends StatefulWidget {
  const StageSetupDialog({super.key, required this.teamCount});

  final int teamCount;

  @override
  State<StageSetupDialog> createState() => _StageSetupDialogState();
}

class _StageSetupDialogState extends State<StageSetupDialog> {
  late int _groups = widget.teamCount >= 8 ? 2 : 1;
  late int _qualifiers = _defaultQualifiers(_groups);
  bool _shuffle = true;

  int get _maxGroups => (widget.teamCount ~/ 2).clamp(1, 8);
  int get _smallestGroup => widget.teamCount ~/ _groups;

  int _defaultQualifiers(int groups) {
    if (groups == 1) return widget.teamCount >= 4 ? 4 : 2;
    return 2.clamp(1, widget.teamCount ~/ groups);
  }

  int get _matchCount {
    var total = 0;
    for (final g in drawGroups(
      List.generate(widget.teamCount, (i) => '$i'),
      _groups,
    )) {
      final n = g.teamIds.length;
      total += n * (n - 1) ~/ 2;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final going = _qualifiers * _groups;
    return AlertDialog(
      title: Text(tr('Create fixtures')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Groups')),
            _Stepper(
              value: _groups,
              min: 1,
              max: _maxGroups,
              label: _groups == 1 ? tr('One league') : '$_groups',
              onChanged: (v) => setState(() {
                _groups = v;
                _qualifiers = _defaultQualifiers(v);
              }),
            ),
            const SizedBox(height: 12),
            Text(
              _groups == 1
                  ? tr('Teams going to the knockouts')
                  : tr('Teams going through from each group'),
            ),
            _Stepper(
              value: _qualifiers,
              min: 0,
              max: _smallestGroup,
              label: _qualifiers == 0 ? tr('No knockouts') : '$_qualifiers',
              onChanged: (v) => setState(() => _qualifiers = v),
            ),
            if (_groups > 1)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _shuffle,
                onChanged: (v) => setState(() => _shuffle = v),
                title: Text(tr('Draw groups at random')),
              ),
            const SizedBox(height: 8),
            Text(
              [
                '$_matchCount ${tr('matches')}',
                if (going >= 2) '$going ${tr('teams in the knockouts')}',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop<StageSetup>(context, (
            groups: _groups,
            qualifiers: going >= 2 ? _qualifiers : 0,
            shuffle: _groups > 1 && _shuffle,
          )),
          child: Text(tr('Create')),
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
  });

  final int value;
  final int min;
  final int max;
  final String label;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          onPressed: value > min ? () => onChanged(value - 1) : null,
        ),
        Expanded(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          onPressed: value < max ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Points tables
// ---------------------------------------------------------------------------

/// One points table per group (or one for the league). The places that go
/// through to the knockouts are marked.
class GroupStandingsView extends StatelessWidget {
  const GroupStandingsView({
    super.key,
    required this.tournament,
    required this.matches,
  });

  final Tournament tournament;
  final List<CricketMatch> matches;

  @override
  Widget build(BuildContext context) {
    final names = teamNamesFrom(matches);
    final stages = TournamentStages(tournament, matches);
    final standings = stages.standings();
    final going = tournament.qualifiersPerGroup;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        for (final (group, rows) in standings) ...[
          if (group.name.isNotEmpty)
            SectionTitle('${tr('Group')} ${group.name}'),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _PointsTable(rows: rows, names: names, qualifiers: going),
          ),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            [
              tr('2 points for a win, 1 for a tie or no result.'),
              if (going > 0)
                '${tr('Marked teams go to the knockouts')}: '
                    '${tr('top')} $going${standings.length > 1 ? ' ${tr('of each group')}' : ''}.',
            ].join(' '),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _PointsTable extends StatelessWidget {
  const _PointsTable({
    required this.rows,
    required this.names,
    required this.qualifiers,
  });

  final List<PointsRow> rows;
  final Map<String, String> names;
  final int qualifiers;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium;
    final qualify = Theme.of(context).colorScheme.primaryContainer;
    return DataTable(
      columnSpacing: 18,
      columns: [
        DataColumn(label: Text(tr('Team'), style: style)),
        DataColumn(label: Text('P', style: style), numeric: true),
        DataColumn(label: Text('W', style: style), numeric: true),
        DataColumn(label: Text('L', style: style), numeric: true),
        DataColumn(label: Text('T/NR', style: style), numeric: true),
        DataColumn(label: Text('Pts', style: style), numeric: true),
        DataColumn(label: Text('NRR', style: style), numeric: true),
      ],
      rows: [
        for (final (i, r) in rows.indexed)
          DataRow(
            color: i < qualifiers ? WidgetStatePropertyAll(qualify) : null,
            cells: [
              DataCell(Text('${i + 1}. ${names[r.teamId] ?? r.teamId}')),
              DataCell(Text('${r.played}')),
              DataCell(Text('${r.won}')),
              DataCell(Text('${r.lost}')),
              DataCell(Text('${r.tied + r.noResult}')),
              DataCell(
                Text(
                  '${r.points}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              DataCell(
                Text(
                  '${r.netRunRate >= 0 ? '+' : ''}${r.netRunRate.toStringAsFixed(3)}',
                ),
              ),
            ],
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Knockouts
// ---------------------------------------------------------------------------

class KnockoutView extends StatelessWidget {
  const KnockoutView({
    super.key,
    required this.tournament,
    required this.matches,
    required this.isOwner,
  });

  final Tournament tournament;
  final List<CricketMatch> matches;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    final stages = TournamentStages(tournament, matches);
    final names = teamNamesFrom(matches);
    String name(String? id) =>
        id == null ? tr('To be decided') : names[id] ?? tr('Team');

    if (!tournament.hasKnockouts) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            tournament.qualifiersPerGroup > 0
                ? '${tr('Knockouts start when the group stage is over.')} '
                      '${tr('Teams going through from each group')}: '
                      '${tournament.qualifiersPerGroup}.'
                : tr('Knockouts start when the group stage is over.'),
          ),
          if (isOwner) ...[
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: matches.isEmpty
                  ? null
                  : () => _startKnockouts(context, stages),
              icon: const Icon(Icons.account_tree),
              label: Text(tr('Start knockouts')),
            ),
          ],
        ],
      );
    }

    final bracket = stages.bracket();
    final champion = Knockout.champion(bracket);
    final toCreate = stages.tiesToCreate();
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (champion != null)
          Card(
            margin: const EdgeInsets.all(16),
            color: const Color(0xFFFEF3C7),
            child: ListTile(
              leading: const Icon(Icons.emoji_events, color: Color(0xFFB45309)),
              title: Text(name(champion)),
              subtitle: Text(tr('Champions')),
            ),
          ),
        if (isOwner && toCreate.isNotEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton.icon(
              onPressed: () async {
                var count = 0;
                final ok = await runSafely(context, () async {
                  count = await context
                      .read(tournamentRepositoryProvider)
                      .createKnockoutMatches(tournament, matches);
                });
                if (ok && context.mounted) {
                  showMessage(context, '$count ${tr('matches')}');
                }
              },
              icon: const Icon(Icons.add),
              label: Text(
                '${tr('Create knockout matches')} (${toCreate.length})',
              ),
            ),
          ),
        for (final round in bracket) ...[
          SectionTitle(knockoutRoundName(round.first.round, bracket.length)),
          for (final tie in round)
            if (stages.matchFor(tie.round, tie.slot) case final m?)
              MatchTile(match: m)
            else
              ListTile(
                dense: true,
                leading: Icon(
                  tie.bye ? Icons.fast_forward : Icons.hourglass_empty,
                ),
                title: Text(
                  tie.bye
                      ? name(tie.teamAId)
                      : '${name(tie.teamAId)} vs ${name(tie.teamBId)}',
                ),
                subtitle: Text(
                  tie.bye ? tr('Goes through with a bye') : tr('Not started'),
                ),
              ),
        ],
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            tr(
              'If a knockout match has no result, the higher-placed team goes through.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Future<void> _startKnockouts(
    BuildContext context,
    TournamentStages stages,
  ) async {
    final groups = tournament.groupsOrLeague;
    final smallest = groups
        .map((g) => g.teamIds.length)
        .fold<int>(1 << 30, (a, b) => a < b ? a : b);
    final perGroup = await showDialog<int>(
      context: context,
      builder: (_) => _StartKnockoutsDialog(
        initial: tournament.qualifiersPerGroup > 0
            ? tournament.qualifiersPerGroup
            : (groups.length == 1 ? 4 : 2),
        max: smallest,
        groups: groups.length,
        unfinished: stages.unfinishedGroupMatches,
      ),
    );
    if (perGroup == null || !context.mounted) return;
    final seeds = stages.seedsFromTables(perGroup);
    if (seeds.length < 2) {
      showMessage(context, tr('At least 2 teams must go through.'));
      return;
    }
    await runSafely(
      context,
      () => context
          .read(tournamentRepositoryProvider)
          .startKnockouts(tournament, matches, seeds, perGroup),
    );
  }
}

class _StartKnockoutsDialog extends StatefulWidget {
  const _StartKnockoutsDialog({
    required this.initial,
    required this.max,
    required this.groups,
    required this.unfinished,
  });

  final int initial;
  final int max;
  final int groups;
  final int unfinished;

  @override
  State<_StartKnockoutsDialog> createState() => _StartKnockoutsDialogState();
}

class _StartKnockoutsDialogState extends State<_StartKnockoutsDialog> {
  late int _value = widget.initial.clamp(1, widget.max < 1 ? 1 : widget.max);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Start knockouts')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.groups == 1
                ? tr('Teams going to the knockouts')
                : tr('Teams going through from each group'),
          ),
          _Stepper(
            value: _value,
            min: 1,
            max: widget.max,
            label: '$_value',
            onChanged: (v) => setState(() => _value = v),
          ),
          Text(
            tr(
              'Teams are placed from the points table. This cannot be changed later.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (widget.unfinished > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${widget.unfinished} ${tr('group matches are not finished yet.')}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _value),
          child: Text(tr('Start knockouts')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Entries: teams from other organisers ask to play
// ---------------------------------------------------------------------------

/// For the organiser: requests to approve. For anyone else signed in: a
/// button to enter one of their own teams, and the status of their requests.
class TournamentEntriesSection extends ConsumerWidget {
  const TournamentEntriesSection({
    super.key,
    required this.tournament,
    required this.isOwner,
    required this.myUid,
  });

  final Tournament tournament;
  final bool isOwner;
  final String? myUid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (myUid == null) return const SizedBox.shrink();
    final entries =
        ref.watch(tournamentEntriesProvider(tournament.id)).value ??
        const <TournamentEntry>[];
    if (isOwner) {
      final pending = entries
          .where((e) => e.status == TournamentEntry.applied)
          .toList();
      if (pending.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          SectionTitle(tr('Requests to join')),
          for (final e in pending)
            ListTile(
              leading: TeamBadge(shortName: e.shortName, color: 0xFF1E6F3E),
              title: Text(e.teamName),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: tr('Reject'),
                    icon: const Icon(Icons.close),
                    onPressed: () => runSafely(
                      context,
                      () => context
                          .read(tournamentRepositoryProvider)
                          .decideEntry(tournament, e, approve: false),
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Approve'),
                    icon: const Icon(Icons.check),
                    onPressed: () => runSafely(
                      context,
                      () => context
                          .read(tournamentRepositoryProvider)
                          .decideEntry(tournament, e, approve: true),
                    ),
                  ),
                ],
              ),
            ),
          const Divider(),
        ],
      );
    }

    final mine = entries.where((e) => e.ownerId == myUid).toList();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.how_to_reg),
          title: Text(tr('Enter my team')),
          subtitle: Text(tr('The organiser approves each team.')),
          onTap: () => _apply(context, ref, entries),
        ),
        for (final e in mine)
          ListTile(
            dense: true,
            title: Text(e.teamName),
            subtitle: Text(switch (e.status) {
              TournamentEntry.approved => tr('Approved'),
              TournamentEntry.rejected => tr('Not accepted'),
              _ => tr('Waiting for the organiser'),
            }),
            trailing: e.status == TournamentEntry.applied
                ? TextButton(
                    onPressed: () => runSafely(
                      context,
                      () => context
                          .read(tournamentRepositoryProvider)
                          .deleteEntry(tournament.id, e.teamId),
                    ),
                    child: Text(tr('Withdraw')),
                  )
                : null,
          ),
        const Divider(),
      ],
    );
  }

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    List<TournamentEntry> entries,
  ) async {
    final taken = {...tournament.teamIds, ...entries.map((e) => e.teamId)};
    final team = await showModalBottomSheet<Team>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => Consumer(
        builder: (ctx, ref, _) {
          final teams = [
            for (final t in ref.watch(myTeamsProvider).value ?? const <Team>[])
              if (!taken.contains(t.id)) t,
          ];
          return ListView(
            children: [
              SectionTitle(tr('Enter my team')),
              if (teams.isEmpty) EmptyState(tr('Create a team first')),
              for (final t in teams)
                ListTile(
                  leading: TeamBadge(
                    shortName: t.shortName,
                    color: t.colorValue,
                  ),
                  title: Text(t.name),
                  onTap: () => Navigator.pop(ctx, t),
                ),
            ],
          );
        },
      ),
    );
    if (team == null || !context.mounted) return;
    final ok = await runSafely(
      context,
      () => context
          .read(tournamentRepositoryProvider)
          .applyToTournament(tournament.id, team),
    );
    if (ok && context.mounted) {
      showMessage(context, tr('Request sent to the organiser'));
    }
  }
}
