import 'package:cricket_app/core/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/features/teams/application/team_providers.dart';
import 'package:cricket_app/features/tournaments/application/tournament_providers.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/features/notifications/data/notifications.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/export/presentation/share_pdf.dart';
import 'package:cricket_app/features/matches/presentation/match_page.dart';
import 'package:cricket_app/features/matches/presentation/matches_page.dart';
import 'package:cricket_app/features/matches/presentation/sponsor_editor.dart';
import 'package:cricket_app/features/teams/presentation/teams_page.dart';

class TournamentsPage extends StatelessWidget {
  const TournamentsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Tournaments'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context),
        icon: const Icon(Icons.add),
        label: Text(tr('New tournament')),
      ),
      body: StreamView<List<Tournament>>(
        stream: context.read(tournamentRepositoryProvider).tournaments(),
        builder: (context, list) => list.isEmpty
            ? EmptyState(tr('New tournament'), icon: Icons.emoji_events)
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  for (final t in list)
                    ListTile(
                      leading: const Icon(Icons.emoji_events),
                      title: Text(t.name),
                      subtitle: Text(
                        [
                          if (t.city.isNotEmpty) t.city,
                          '${t.teamIds.length} ${tr('Teams')}',
                          '${t.overs} ${tr('Overs')}',
                        ].join(' · '),
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TournamentPage(tournamentId: t.id),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Future<void> _create(BuildContext context) async {
    final t = await showDialog<Tournament>(
      context: context,
      builder: (_) => const _TournamentDialog(),
    );
    if (t == null || !context.mounted) return;
    Tournament? created;
    await runSafely(context, () async {
      created = await context
          .read(tournamentRepositoryProvider)
          .createTournament(t);
    });
    if (created != null && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TournamentPage(tournamentId: created!.id),
        ),
      );
    }
  }
}

/// Create or edit a tournament's settings, including the sponsor banner.
class _TournamentDialog extends StatefulWidget {
  const _TournamentDialog({this.initial});

  final Tournament? initial;

  @override
  State<_TournamentDialog> createState() => _TournamentDialogState();
}

class _TournamentDialogState extends State<_TournamentDialog> {
  late final _name = TextEditingController(text: widget.initial?.name);
  late final _city = TextEditingController(
    text: widget.initial?.city ?? AuthService.instance.profile?.city,
  );
  late final _overs = TextEditingController(
    text: '${widget.initial?.overs ?? 10}',
  );
  late final _players = TextEditingController(
    text: '${widget.initial?.playersPerSide ?? 11}',
  );
  late final _sponsor = TextEditingController(
    text: widget.initial?.sponsorName,
  );
  late final _sponsorText = TextEditingController(
    text: widget.initial?.sponsorText,
  );
  late String _logo = widget.initial?.sponsorLogoId ?? '';

  @override
  void dispose() {
    for (final c in [_name, _city, _overs, _players, _sponsor, _sponsorText]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.initial == null ? tr('New tournament') : widget.initial!.name,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('Tournament name')),
            ),
            TextField(
              controller: _city,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('City / village')),
            ),
            TextField(
              controller: _overs,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: tr('Overs per side')),
            ),
            TextField(
              controller: _players,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: tr('Players')),
            ),
            TextField(
              controller: _sponsor,
              decoration: InputDecoration(labelText: tr('Sponsor')),
            ),
            TextField(
              controller: _sponsorText,
              decoration: InputDecoration(labelText: tr('Sponsor message')),
            ),
            SponsorLogoField(
              logoId: _logo,
              onChanged: (v) => setState(() => _logo = v),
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
          onPressed: () {
            if (_name.text.trim().isEmpty) return;
            final base = widget.initial;
            Navigator.pop(
              context,
              Tournament(
                id: base?.id ?? '',
                name: _name.text.trim(),
                city: _city.text.trim(),
                ownerId: base?.ownerId ?? '',
                teamIds: base?.teamIds,
                overs: int.tryParse(_overs.text) ?? 10,
                playersPerSide: (int.tryParse(_players.text) ?? 11).clamp(
                  2,
                  11,
                ),
                startDate: base?.startDate,
                sponsorName: _sponsor.text.trim(),
                sponsorText: _sponsorText.text.trim(),
                sponsorLogoId: _logo,
              ),
            );
          },
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}

class TournamentPage extends StatelessWidget {
  const TournamentPage({super.key, required this.tournamentId});

  final String tournamentId;

  @override
  Widget build(BuildContext context) {
    return StreamView<Tournament?>(
      stream: context
          .read(tournamentRepositoryProvider)
          .tournament(tournamentId),
      builder: (context, t) {
        if (t == null) return const Scaffold(body: EmptyState('Not found'));
        final isOwner = t.ownerId == AuthService.instance.uid;
        return DefaultTabController(
          length: 4,
          child: Scaffold(
            appBar: AppBar(
              title: Text(t.name),
              actions: [
                FollowButton(topic: Notifications.tournamentTopic(t.id)),
                IconButton(
                  tooltip: tr('Share tournament link'),
                  icon: const Icon(Icons.share),
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(
                      text:
                          '🏆 ${t.name}\n${tr('Fixtures, points table and top players')}: '
                          '${AppConfig.tournamentUrl(t.id)}',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: tr('Share tournament PDF'),
                  icon: const Icon(Icons.picture_as_pdf),
                  onPressed: () async {
                    final matches = await context.read(
                      tournamentMatchesProvider(t.id).future,
                    );
                    if (context.mounted) {
                      await shareTournamentPdf(context, t, matches);
                    }
                  },
                ),
                if (isOwner)
                  IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () async {
                      final edited = await showDialog<Tournament>(
                        context: context,
                        builder: (_) => _TournamentDialog(initial: t),
                      );
                      if (edited != null && context.mounted) {
                        await runSafely(
                          context,
                          () => context
                              .read(tournamentRepositoryProvider)
                              .saveTournament(edited),
                        );
                      }
                    },
                  ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: tr('Fixtures')),
                  Tab(text: tr('Points table')),
                  Tab(text: tr('Leaderboard')),
                  Tab(text: tr('Teams')),
                ],
              ),
            ),
            bottomNavigationBar: const BannerAdBox(),
            body: AsyncView<List<CricketMatch>>(
              provider: tournamentMatchesProvider(t.id),
              builder: (context, matches) => TabBarView(
                children: [
                  _Fixtures(tournament: t, matches: matches, isOwner: isOwner),
                  _PointsTableView(tournament: t, matches: matches),
                  _Leaderboard(matches: matches),
                  _TournamentTeams(tournament: t, isOwner: isOwner),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Fixtures extends StatelessWidget {
  const _Fixtures({
    required this.tournament,
    required this.matches,
    required this.isOwner,
  });

  final Tournament tournament;
  final List<CricketMatch> matches;
  final bool isOwner;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        SponsorBanner(
          name: tournament.sponsorName,
          text: tournament.sponsorText,
          logoId: tournament.sponsorLogoId,
        ),
        if (isOwner)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (matches.isEmpty && tournament.teamIds.length >= 2)
                  FilledButton.icon(
                    onPressed: () async {
                      var count = 0;
                      final ok = await runSafely(context, () async {
                        count = await context
                            .read(tournamentRepositoryProvider)
                            .generateRoundRobin(tournament);
                      });
                      if (ok && context.mounted) {
                        showMessage(context, '$count matches created');
                      }
                    },
                    icon: const Icon(Icons.auto_awesome),
                    label: Text(tr('Create round-robin fixtures')),
                  ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => NewMatchPage(tournament: tournament),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text(tr('New match')),
                ),
              ],
            ),
          ),
        if (matches.isEmpty)
          EmptyState(
            tournament.teamIds.length < 2 ? tr('Add teams') : tr('Fixtures'),
          ),
        for (final m in matches) MatchTile(match: m),
      ],
    );
  }
}

class _PointsTableView extends StatelessWidget {
  const _PointsTableView({required this.tournament, required this.matches});

  final Tournament tournament;
  final List<CricketMatch> matches;

  @override
  Widget build(BuildContext context) {
    final names = <String, String>{};
    for (final m in matches) {
      names[m.teamA.id] = m.teamA.name;
      names[m.teamB.id] = m.teamB.name;
    }
    final completed = [
      for (final m in matches)
        if (m.status == MatchStatus.completed && m.inningsSummaries.isNotEmpty)
          CompletedMatch(
            teamAId: m.teamA.id,
            teamBId: m.teamB.id,
            maxLegalBalls: m.overs * m.ballsPerOver,
            innings: m.inningsSummaries,
            winnerTeamId: m.winnerTeamId,
            isTie: m.isTie,
          )
        else if (m.status == MatchStatus.abandoned)
          CompletedMatch(
            teamAId: m.teamA.id,
            teamBId: m.teamB.id,
            maxLegalBalls: m.overs * m.ballsPerOver,
            innings: const [],
            noResult: true,
          ),
    ];
    final rows = PointsTable.build(tournament.teamIds, completed);
    final style = Theme.of(context).textTheme.labelMedium;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columnSpacing: 18,
          columns: [
            DataColumn(label: Text('Team', style: style)),
            DataColumn(label: Text('P', style: style), numeric: true),
            DataColumn(label: Text('W', style: style), numeric: true),
            DataColumn(label: Text('L', style: style), numeric: true),
            DataColumn(label: Text('T/NR', style: style), numeric: true),
            DataColumn(label: Text('Pts', style: style), numeric: true),
            DataColumn(label: Text('NRR', style: style), numeric: true),
          ],
          rows: [
            for (final r in rows)
              DataRow(
                cells: [
                  DataCell(Text(names[r.teamId] ?? r.teamId)),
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
        ),
      ),
    );
  }
}

class _Leaderboard extends StatelessWidget {
  const _Leaderboard({required this.matches});

  final List<CricketMatch> matches;

  @override
  Widget build(BuildContext context) {
    final totals = <String, Map<String, dynamic>>{};
    for (final m in matches.where((m) => m.status == MatchStatus.completed)) {
      for (final e in m.playerMatchStats.entries) {
        final p = Map<String, dynamic>.from(e.value as Map);
        final t = totals.putIfAbsent(
          e.key,
          () => {
            'name': p['name'],
            'runs': 0,
            'balls': 0,
            'wickets': 0,
            'runsConceded': 0,
            'points': 0,
            'potm': 0,
          },
        );
        t['points'] =
            (t['points'] as int) + ((p['points'] as num?)?.toInt() ?? 0);
        t['runs'] = (t['runs'] as int) + (p['runs'] as num).toInt();
        t['balls'] = (t['balls'] as int) + (p['balls'] as num).toInt();
        t['wickets'] = (t['wickets'] as int) + (p['wickets'] as num).toInt();
        t['runsConceded'] =
            (t['runsConceded'] as int) + (p['runsConceded'] as num).toInt();
      }
      final potm = m.awards['playerOfMatch'] as Map?;
      final winner = potm == null ? null : totals[potm['id']];
      if (winner != null) winner['potm'] = (winner['potm'] as int) + 1;
    }
    final byPoints =
        totals.values.where((t) => (t['points'] as int) > 0).toList()
          ..sort((a, b) => (b['points'] as int).compareTo(a['points'] as int));
    final byRuns = totals.values.where((t) => (t['runs'] as int) > 0).toList()
      ..sort((a, b) => (b['runs'] as int).compareTo(a['runs'] as int));
    final byWickets =
        totals.values.where((t) => (t['wickets'] as int) > 0).toList()..sort((
          a,
          b,
        ) {
          final w = (b['wickets'] as int).compareTo(a['wickets'] as int);
          return w != 0
              ? w
              : (a['runsConceded'] as int).compareTo(b['runsConceded'] as int);
        });
    if (totals.isEmpty) return EmptyState(tr('Leaderboard'));
    return ListView(
      children: [
        if (byPoints.isNotEmpty)
          Card(
            margin: const EdgeInsets.all(16),
            color: const Color(0xFFFEF3C7),
            child: ListTile(
              leading: const Icon(Icons.emoji_events, color: Color(0xFFB45309)),
              title: Text('${byPoints.first['name']}'),
              subtitle: Text(
                '${tr('Player of the tournament')} · ${byPoints.first['points']} MVP pts',
              ),
            ),
          ),
        if (byRuns.isNotEmpty || byWickets.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                if (byRuns.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.sports_cricket, size: 18),
                    label: Text(
                      '${tr('Best batter')}: ${byRuns.first['name']}',
                    ),
                  ),
                if (byWickets.isNotEmpty)
                  Chip(
                    avatar: const Icon(Icons.sports_baseball, size: 18),
                    label: Text(
                      '${tr('Best bowler')}: ${byWickets.first['name']}',
                    ),
                  ),
              ],
            ),
          ),
        SectionTitle(tr('MVP points')),
        for (final (i, t) in byPoints.take(10).indexed)
          ListTile(
            dense: true,
            leading: Text('${i + 1}'),
            title: Text('${t['name']}'),
            subtitle: (t['potm'] as int) > 0
                ? Text('${tr('Player of the match')} × ${t['potm']}')
                : null,
            trailing: Text(
              '${t['points']} pts',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        SectionTitle(tr('Most runs')),
        for (final (i, t) in byRuns.take(10).indexed)
          ListTile(
            dense: true,
            leading: Text('${i + 1}'),
            title: Text('${t['name']}'),
            trailing: Text(
              '${t['runs']} (${t['balls']})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        SectionTitle(tr('Most wickets')),
        for (final (i, t) in byWickets.take(10).indexed)
          ListTile(
            dense: true,
            leading: Text('${i + 1}'),
            title: Text('${t['name']}'),
            trailing: Text(
              '${t['wickets']} wkts · ${t['runsConceded']} runs',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
      ],
    );
  }
}

class _TournamentTeams extends StatefulWidget {
  const _TournamentTeams({required this.tournament, required this.isOwner});

  final Tournament tournament;
  final bool isOwner;

  @override
  State<_TournamentTeams> createState() => _TournamentTeamsState();
}

class _TournamentTeamsState extends State<_TournamentTeams> {
  late Future<List<Team>> _teams;
  String _loaded = '';

  void _load() {
    _loaded = widget.tournament.teamIds.join(',');
    _teams = context
        .read(teamRepositoryProvider)
        .teamsByIds(widget.tournament.teamIds);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _TournamentTeams oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tournament.teamIds.join(',') != _loaded) _load();
  }

  Future<void> _addTeam() async {
    final team = await showModalBottomSheet<Team>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Consumer(
        builder: (ctx, ref, _) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(tr('New team')),
              onTap: () async {
                final t = await createTeamFlow(ctx, open: false);
                if (t != null && ctx.mounted) Navigator.pop(ctx, t);
              },
            ),
            for (final t in ref.watch(myTeamsProvider).value ?? const <Team>[])
              if (!widget.tournament.teamIds.contains(t.id))
                ListTile(
                  leading: TeamBadge(
                    shortName: t.shortName,
                    color: t.colorValue,
                  ),
                  title: Text(t.name),
                  onTap: () => Navigator.pop(ctx, t),
                ),
          ],
        ),
      ),
    );
    if (team == null || !mounted) return;
    widget.tournament.teamIds.add(team.id);
    await runSafely(
      context,
      () => context
          .read(tournamentRepositoryProvider)
          .saveTournament(widget.tournament),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Team>>(
      future: _teams,
      builder: (context, snap) => ListView(
        children: [
          if (widget.isOwner)
            ListTile(
              leading: const Icon(Icons.group_add),
              title: Text(tr('Add teams')),
              onTap: _addTeam,
            ),
          for (final t in snap.data ?? const <Team>[])
            ListTile(
              leading: TeamBadge(shortName: t.shortName, color: t.colorValue),
              title: Text(t.name),
              subtitle: Text('${t.playerIds.length} ${tr('Players')}'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => TeamPage(teamId: t.id)),
              ),
            ),
        ],
      ),
    );
  }
}
