import 'package:cricket_app/core/providers.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/features/teams/application/team_providers.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/core/widgets/area_picker.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/players/presentation/profile_page.dart';

const teamColors = [
  0xFF1E6F3E,
  0xFF1D4ED8,
  0xFFB91C1C,
  0xFF7C3AED,
  0xFFEA580C,
  0xFF0F766E,
  0xFFBE185D,
  0xFF334155,
];

class TeamsPage extends StatelessWidget {
  const TeamsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('My teams'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => createTeamFlow(context),
        icon: const Icon(Icons.add),
        label: Text(tr('New team')),
      ),
      body: AsyncView<List<Team>>(
        provider: myTeamsProvider,
        builder: (context, teams) => teams.isEmpty
            ? EmptyState(tr('No teams yet. Create your first team.'))
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  for (final t in teams)
                    ListTile(
                      leading: TeamBadge(
                        shortName: t.shortName,
                        color: t.colorValue,
                      ),
                      title: Text(t.name),
                      subtitle: Text(
                        '${t.playerIds.length} ${tr('Players')}'
                        '${t.city.isEmpty ? '' : ' · ${t.city}'}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => TeamPage(teamId: t.id),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

/// Asks for team details, creates it and opens it. Returns the new team.
Future<Team?> createTeamFlow(BuildContext context, {bool open = true}) async {
  final team = await showDialog<Team>(
    context: context,
    builder: (_) => const _NewTeamDialog(),
  );
  if (team != null && open && context.mounted) {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TeamPage(teamId: team.id)),
    );
  }
  return team;
}

class _NewTeamDialog extends StatefulWidget {
  const _NewTeamDialog();

  @override
  State<_NewTeamDialog> createState() => _NewTeamDialogState();
}

class _NewTeamDialogState extends State<_NewTeamDialog> {
  final _name = TextEditingController();
  final _short = TextEditingController();
  final _city = TextEditingController(
    text: AuthService.instance.profile?.city ?? '',
  );
  int _color = teamColors.first;
  String _locality = '';
  String _geohash5 = '';
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _short.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    var short = _short.text.trim();
    if (short.isEmpty) {
      short = name.replaceAll(' ', '');
      short = short.substring(0, short.length < 3 ? short.length : 3);
    }
    setState(() => _busy = true);
    Team? team;
    await runSafely(context, () async {
      team = await context
          .read(teamRepositoryProvider)
          .createTeam(
            name: name,
            shortName: short,
            city: _city.text,
            colorValue: _color,
            locality: _locality,
            geohash5: _geohash5,
          );
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (team != null) Navigator.pop(context, team);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('New team')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('Team name')),
            ),
            TextField(
              controller: _short,
              maxLength: 3,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: tr('Short name (3 letters)'),
              ),
            ),
            TextField(
              controller: _city,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: tr('City / village')),
            ),
            const SizedBox(height: 8),
            AreaPicker(
              locality: _locality,
              geohash5: _geohash5,
              onChanged: (l, g) => setState(() {
                _locality = l;
                _geohash5 = g;
              }),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in teamColors)
                  GestureDetector(
                    onTap: () => setState(() => _color = c),
                    child: CircleAvatar(
                      backgroundColor: Color(c),
                      radius: 16,
                      child: _color == c
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 18,
                            )
                          : null,
                    ),
                  ),
              ],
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
          onPressed: _busy ? null : _create,
          child: Text(tr('Save')),
        ),
      ],
    );
  }
}

class TeamPage extends StatelessWidget {
  const TeamPage({super.key, required this.teamId});

  final String teamId;

  @override
  Widget build(BuildContext context) {
    return StreamView<Team?>(
      stream: context.read(teamRepositoryProvider).team(teamId),
      builder: (context, team) {
        if (team == null) {
          return const Scaffold(body: EmptyState('Team not found'));
        }
        final uid = AuthService.instance.uid;
        final canEdit = team.isAdmin(uid);
        return Scaffold(
          appBar: AppBar(
            title: Text(team.name),
            actions: [
              if (canEdit)
                IconButton(
                  tooltip: tr('Team settings'),
                  icon: const Icon(Icons.settings),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _TeamSettingsDialog(team: team),
                  ),
                ),
            ],
          ),
          floatingActionButton: canEdit
              ? FloatingActionButton.extended(
                  onPressed: () => _addPlayer(context, team),
                  icon: const Icon(Icons.person_add),
                  label: Text(tr('Add player')),
                )
              : null,
          body: _TeamPlayers(
            team: team,
            canEdit: canEdit,
            isOwner: team.ownerId == uid,
          ),
        );
      },
    );
  }

  Future<void> _addPlayer(BuildContext context, Team team) async {
    final player = await pickOrCreatePlayer(context, exclude: team.playerIds);
    if (player == null || !context.mounted) return;
    team.playerIds.add(player.id);
    await runSafely(
      context,
      () => context.read(teamRepositoryProvider).saveTeam(team),
    );
  }
}

class _TeamPlayers extends StatefulWidget {
  const _TeamPlayers({
    required this.team,
    required this.canEdit,
    required this.isOwner,
  });

  final Team team;
  final bool canEdit;

  /// Only the owner makes other people admins.
  final bool isOwner;

  @override
  State<_TeamPlayers> createState() => _TeamPlayersState();
}

class _TeamPlayersState extends State<_TeamPlayers> {
  late Future<List<Player>> _players;
  List<String> _loadedIds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _TeamPlayers old) {
    super.didUpdateWidget(old);
    if (widget.team.playerIds.join(',') != _loadedIds.join(',')) _load();
  }

  void _load() {
    _loadedIds = [...widget.team.playerIds];
    _players = context.read(playerRepositoryProvider).playersByIds(_loadedIds);
  }

  Future<void> _menu(Player p, String action) async {
    final team = widget.team;
    final repo = context.read(teamRepositoryProvider);
    if (action == 'admin' || action == 'unadmin') {
      await runSafely(
        context,
        () => repo.setAdmin(team, p.userId!, admin: action == 'admin'),
      );
      return;
    }
    switch (action) {
      case 'captain':
        team.captainId = p.id;
      case 'vice':
        team.viceCaptainId = p.id;
      case 'keeper':
        team.keeperId = p.id;
      case 'remove':
        team.playerIds.remove(p.id);
        if (team.captainId == p.id) team.captainId = null;
        if (team.viceCaptainId == p.id) team.viceCaptainId = null;
        if (team.keeperId == p.id) team.keeperId = null;
    }
    await runSafely(context, () => repo.saveTeam(team));
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.team;
    return FutureBuilder<List<Player>>(
      future: _players,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final players = snap.data!;
        if (players.isEmpty) return EmptyState(tr('Add player'));
        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final p in players)
              ListTile(
                leading: CircleAvatar(
                  child: Text(p.name.isEmpty ? '?' : p.name[0]),
                ),
                title: Text(
                  [
                    p.name,
                    if (team.captainId == p.id) '(C)',
                    if (team.viceCaptainId == p.id) '(VC)',
                    if (team.keeperId == p.id) '(WK)',
                  ].join(' '),
                ),
                subtitle: Text(
                  [
                    roleLabel(p.role),
                    if (p.userId != null && team.isAdmin(p.userId))
                      tr('Team admin'),
                  ].join(' · '),
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PlayerPage(playerId: p.id)),
                ),
                trailing: widget.canEdit
                    ? PopupMenuButton<String>(
                        onSelected: (a) => _menu(p, a),
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'captain',
                            child: Text(tr('Captain')),
                          ),
                          PopupMenuItem(
                            value: 'vice',
                            child: Text(tr('Vice-captain')),
                          ),
                          PopupMenuItem(
                            value: 'keeper',
                            child: Text(tr('Wicket-keeper')),
                          ),
                          // Only people with their own account can manage.
                          if (widget.isOwner &&
                              p.userId != null &&
                              p.userId != team.ownerId)
                            team.isAdmin(p.userId)
                                ? PopupMenuItem(
                                    value: 'unadmin',
                                    child: Text(tr('Remove as team admin')),
                                  )
                                : PopupMenuItem(
                                    value: 'admin',
                                    child: Text(tr('Make team admin')),
                                  ),
                          PopupMenuItem(
                            value: 'remove',
                            child: Text(tr('Remove')),
                          ),
                        ],
                      )
                    : null,
              ),
          ],
        );
      },
    );
  }
}

/// Area and "looking for players" switch, for team admins.
class _TeamSettingsDialog extends StatefulWidget {
  const _TeamSettingsDialog({required this.team});

  final Team team;

  @override
  State<_TeamSettingsDialog> createState() => _TeamSettingsDialogState();
}

class _TeamSettingsDialogState extends State<_TeamSettingsDialog> {
  late String _locality = widget.team.locality;
  late String _geohash5 = widget.team.geohash5;
  late bool _recruiting = widget.team.recruiting;
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final team = widget.team
      ..locality = _locality
      ..geohash5 = _geohash5
      ..recruiting = _recruiting;
    final ok = await runSafely(
      context,
      () => context.read(teamRepositoryProvider).saveTeam(team),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Team settings')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AreaPicker(
              locality: _locality,
              geohash5: _geohash5,
              onChanged: (l, g) => setState(() {
                _locality = l;
                _geohash5 = g;
              }),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Looking for players')),
              subtitle: Text(
                tr('Players nearby will see that your team is recruiting.'),
              ),
              value: _recruiting,
              onChanged: (v) => setState(() => _recruiting = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save'))),
      ],
    );
  }
}

/// Bottom sheet to find an existing player (by name or phone) or create one.
Future<Player?> pickOrCreatePlayer(
  BuildContext context, {
  List<String> exclude = const [],
}) {
  return showModalBottomSheet<Player>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _PlayerSearchSheet(exclude: exclude),
  );
}

class _PlayerSearchSheet extends StatefulWidget {
  const _PlayerSearchSheet({required this.exclude});

  final List<String> exclude;

  @override
  State<_PlayerSearchSheet> createState() => _PlayerSearchSheetState();
}

class _PlayerSearchSheetState extends State<_PlayerSearchSheet> {
  final _query = TextEditingController();
  List<Player> _results = [];
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _searching = true);
    try {
      final r = await context
          .read(playerRepositoryProvider)
          .searchPlayers(_query.text);
      if (mounted) setState(() => _results = r);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _createNew() async {
    final player = await showDialog<Player>(
      context: context,
      builder: (_) => _NewPlayerDialog(initial: _query.text),
    );
    if (player != null && mounted) Navigator.pop(context, player);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                labelText: tr('Search by name or phone'),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: _search,
                ),
              ),
            ),
            if (_searching) const LinearProgressIndicator(),
            Expanded(
              child: ListView(
                children: [
                  for (final p in _results.where(
                    (p) => !widget.exclude.contains(p.id),
                  ))
                    ListTile(
                      leading: const Icon(Icons.person),
                      title: Text(p.name),
                      subtitle: Text(
                        [
                          roleLabel(p.role),
                          if (p.city.isNotEmpty) p.city,
                        ].join(' · '),
                      ),
                      onTap: () => Navigator.pop(context, p),
                    ),
                  ListTile(
                    leading: const Icon(Icons.person_add_alt_1),
                    title: Text(tr('Add new player')),
                    onTap: _createNew,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NewPlayerDialog extends StatefulWidget {
  const _NewPlayerDialog({required this.initial});

  final String initial;

  @override
  State<_NewPlayerDialog> createState() => _NewPlayerDialogState();
}

class _NewPlayerDialogState extends State<_NewPlayerDialog> {
  late final _name = TextEditingController(
    text: RegExp(r'\d').hasMatch(widget.initial) ? '' : widget.initial,
  );
  late final _phone = TextEditingController(
    text: RegExp(r'\d').hasMatch(widget.initial) ? widget.initial : '',
  );
  PlayingRole _role = PlayingRole.batter;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _busy = true);
    Player? created;
    await runSafely(context, () async {
      created = await context
          .read(playerRepositoryProvider)
          .createPlayer(name: _name.text, phone: _phone.text, role: _role);
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (created != null) Navigator.pop(context, created);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Add new player')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: tr('Name')),
          ),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('Phone number')),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<PlayingRole>(
            initialValue: _role,
            decoration: InputDecoration(labelText: tr('Playing role')),
            items: [
              for (final r in PlayingRole.values)
                DropdownMenuItem(value: r, child: Text(roleLabel(r))),
            ],
            onChanged: (v) => setState(() => _role = v!),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save'))),
      ],
    );
  }
}
