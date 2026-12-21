import 'package:cricket_app/core/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/core/widgets/area_picker.dart';
import 'package:cricket_app/core/widgets/common.dart';

/// The signed-in person's own profile and career stats.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Profile')),
        actions: [
          IconButton(
            tooltip: tr('Edit profile'),
            icon: const Icon(Icons.edit),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ProfileEditPage()),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'out') auth.signOut();
              if (v == 'privacy') {
                SharePlus.instance.share(
                  ShareParams(uri: Uri.parse(AppConfig.privacyUrl)),
                );
              }
              if (v == 'delete') await _confirmDelete(context);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'out', child: Text(tr('Sign out'))),
              const PopupMenuItem(
                value: 'privacy',
                child: Text('Privacy policy'),
              ),
              PopupMenuItem(value: 'delete', child: Text(tr('Delete account'))),
            ],
          ),
        ],
      ),
      body: StreamView<Player?>(
        stream: context.read(playerRepositoryProvider).player(auth.uid!),
        builder: (context, player) => player == null
            ? const EmptyState('Profile not found')
            : PlayerProfileBody(player: player),
      ),
    );
  }
}

Future<void> _confirmDelete(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('Delete account')),
      content: const Text(
        'This deletes your profile and career stats and signs you out. '
        'Your name stays on scorecards of matches already played. '
        'This cannot be undone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(tr('Delete account')),
        ),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await runSafely(context, AuthService.instance.deleteAccount);
  }
}

/// Any player's profile, opened from a team or scorecard.
class PlayerPage extends StatelessWidget {
  const PlayerPage({super.key, required this.playerId});

  final String playerId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Profile'))),
      body: StreamView<Player?>(
        stream: context.read(playerRepositoryProvider).player(playerId),
        builder: (context, player) => player == null
            ? const EmptyState('Player not found')
            : PlayerProfileBody(player: player),
      ),
    );
  }
}

class PlayerProfileBody extends StatelessWidget {
  const PlayerProfileBody({super.key, required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final s = player.stats;
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ListTile(
          leading: CircleAvatar(
            radius: 28,
            child: Text(
              player.name.isEmpty ? '?' : player.name[0].toUpperCase(),
              style: text.titleLarge,
            ),
          ),
          title: Text(player.name, style: text.titleLarge),
          subtitle: Text(
            [
              roleLabel(player.role),
              if (player.city.isNotEmpty) player.city,
            ].join(' · '),
          ),
        ),
        if (_finderSummary(player).isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final t in _finderSummary(player))
                  Chip(label: Text(t), visualDensity: VisualDensity.compact),
              ],
            ),
          ),
        if (player.availability.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.event_available, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(availabilitySummary(player.availability))),
              ],
            ),
          ),
        if (player.battingStyle.isNotEmpty || player.bowlingStyle.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              [
                player.battingStyle,
                player.bowlingStyle,
              ].where((e) => e.isNotEmpty).join(' · '),
            ),
          ),
        SectionTitle(tr('Batting')),
        _StatGrid(
          items: {
            'Matches': '${s.matches}',
            'Innings': '${s.innings}',
            'Runs': '${s.runs}',
            'Highest': '${s.highest}',
            'Average': s.average.toStringAsFixed(1),
            'Strike rate': s.strikeRate.toStringAsFixed(1),
            '4s': '${s.fours}',
            '6s': '${s.sixes}',
            '50s': '${s.fifties}',
            '100s': '${s.hundreds}',
          },
        ),
        SectionTitle(tr('Bowling')),
        _StatGrid(
          items: {
            'Overs': '${s.ballsBowled ~/ 6}.${s.ballsBowled % 6}',
            'Wickets': '${s.wickets}',
            'Runs': '${s.runsConceded}',
            'Economy': s.economy.toStringAsFixed(2),
            'Best': s.bestBowling,
          },
        ),
      ],
    );
  }
}

/// "Sat morning, evening · Sun morning", in week order.
String availabilitySummary(Iterable<WeeklySlot> slots) {
  final byDay = <int, List<DaySlot>>{};
  for (final s in WeeklySlot.parseAll(slots.map((e) => e.key))) {
    byDay.putIfAbsent(s.weekday, () => []).add(s.slot);
  }
  return [
    for (final e in byDay.entries)
      '${dayShortLabel(e.key)} ${e.value.map(daySlotLabel).join(', ')}',
  ].join(' · ');
}

/// Public finder details: area, skill, age group (never a birth date) and
/// formats.
List<String> _finderSummary(Player p) => [
  if (p.locality.isNotEmpty) p.locality,
  if (p.skill != null) skillLabel(p.skill!),
  if (p.ageGroup != null) ageGroupLabel(p.ageGroup!),
  for (final f in p.formats) formatLabel(f),
];

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.items});

  final Map<String, String> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        children: [
          for (final e in items.entries)
            SizedBox(
              width: 110,
              child: Card(
                color: scheme.surfaceContainerHighest,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        e.value,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        tr(e.key),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Create or edit the signed-in person's profile.
class ProfileEditPage extends StatefulWidget {
  const ProfileEditPage({super.key, this.firstTime = false});

  final bool firstTime;

  @override
  State<ProfileEditPage> createState() => _ProfileEditPageState();
}

class _ProfileEditPageState extends State<ProfileEditPage> {
  final _form = GlobalKey<FormState>();
  late final AppUser? _profile = AuthService.instance.profile;
  late final _name = TextEditingController(
    text: _profile?.name.isNotEmpty == true
        ? _profile!.name
        : AuthService.instance.firebaseUser?.displayName ?? '',
  );
  late final _phone = TextEditingController(text: _profile?.phone ?? '');
  late final _city = TextEditingController(text: _profile?.city ?? '');
  late String _language = _profile?.language ?? appLanguage.value;
  PlayingRole _role = PlayingRole.batter;
  String _batting = 'Right-hand bat';
  String _bowling = '';
  bool _busy = false;
  // Local cricket finder (Step 14), kept on a Player so the rules for
  // "who may appear in search" live in one place.
  final _finder = Player(id: '', name: '');

  static const battingStyles = ['Right-hand bat', 'Left-hand bat'];
  static const bowlingStyles = [
    '',
    'Right-arm fast',
    'Right-arm medium',
    'Left-arm fast',
    'Left-arm medium',
    'Right-arm off spin',
    'Right-arm leg spin',
    'Left-arm spin',
  ];

  @override
  void initState() {
    super.initState();
    final uid = AuthService.instance.uid;
    if (uid != null) {
      context.read(playerRepositoryProvider).player(uid).first.then((p) {
        if (p == null || !mounted) return;
        setState(() {
          _role = p.role;
          if (battingStyles.contains(p.battingStyle)) _batting = p.battingStyle;
          if (bowlingStyles.contains(p.bowlingStyle)) _bowling = p.bowlingStyle;
          _finder
            ..locality = p.locality
            ..geohash5 = p.geohash5
            ..skill = p.skill
            ..ageGroup = p.ageGroup
            ..discoverable = p.discoverable;
          _finder.availability
            ..clear()
            ..addAll(p.availability);
          _finder.formats
            ..clear()
            ..addAll(p.formats);
        });
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _city.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await runSafely(context, () async {
      await AuthService.instance.saveProfile(
        name: _name.text.trim(),
        phone: _phone.text.replaceAll(RegExp(r'[^0-9]'), ''),
        city: _city.text.trim(),
        language: _language,
        role: _role.name,
        battingStyle: _batting,
        bowlingStyle: _bowling,
        finder: _finder.finderMap(),
      );
      appLanguage.value = _language;
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && !widget.firstTime) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Your profile'))),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: tr('Name')),
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v ?? '').trim().isEmpty ? tr('Name') : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              decoration: InputDecoration(
                labelText: tr('Phone number'),
                prefixText: '+91 ',
              ),
              keyboardType: TextInputType.phone,
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
                return digits.length < 10 ? tr('Phone number') : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _city,
              decoration: InputDecoration(labelText: tr('City / village')),
              textCapitalization: TextCapitalization.words,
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
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _batting,
              decoration: InputDecoration(labelText: tr('Batting style')),
              items: [
                for (final s in battingStyles)
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) => setState(() => _batting = v!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _bowling,
              decoration: InputDecoration(labelText: tr('Bowling style')),
              items: [
                for (final s in bowlingStyles)
                  DropdownMenuItem(value: s, child: Text(s.isEmpty ? '-' : s)),
              ],
              onChanged: (v) => setState(() => _bowling = v!),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _language,
              decoration: InputDecoration(labelText: tr('Language')),
              items: [
                for (final e in languages.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _language = v!),
            ),
            const SizedBox(height: 8),
            SectionTitle(tr('Find matches near you')),
            _FinderFields(player: _finder, onChanged: () => setState(() {})),
            const SizedBox(height: 8),
            Text(
              tr('When are you usually free?'),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 4),
            AvailabilityGrid(
              selected: _finder.availability,
              onChanged: () => setState(() {}),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(tr('Save')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Area, skill, age group, formats and the "show me in player search"
/// switch. Edits [player] in place and calls [onChanged].
class _FinderFields extends StatelessWidget {
  const _FinderFields({required this.player, required this.onChanged});

  final Player player;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = player;
    final minor = p.ageGroup?.isMinor ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AreaPicker(
          locality: p.locality,
          geohash5: p.geohash5,
          onChanged: (locality, geohash5) {
            p
              ..locality = locality
              ..geohash5 = geohash5;
            onChanged();
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<SkillLevel?>(
          initialValue: p.skill,
          decoration: InputDecoration(labelText: tr('Skill level')),
          items: [
            DropdownMenuItem(value: null, child: Text(tr('Not set'))),
            for (final s in SkillLevel.values)
              DropdownMenuItem(value: s, child: Text(skillLabel(s))),
          ],
          onChanged: (v) {
            p.skill = v;
            onChanged();
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<AgeGroup?>(
          initialValue: p.ageGroup,
          decoration: InputDecoration(labelText: tr('Age group')),
          items: [
            DropdownMenuItem(value: null, child: Text(tr('Not set'))),
            for (final a in AgeGroup.values)
              DropdownMenuItem(value: a, child: Text(ageGroupLabel(a))),
          ],
          onChanged: (v) {
            p.ageGroup = v;
            if (v == null || v.isMinor) p.discoverable = false;
            onChanged();
          },
        ),
        const SizedBox(height: 12),
        Text(
          tr('Formats you play'),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final f in CricketFormat.values)
              FilterChip(
                label: Text(formatLabel(f)),
                selected: p.formats.contains(f),
                onSelected: (on) {
                  on ? p.formats.add(f) : p.formats.remove(f);
                  onChanged();
                },
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Show me in player search')),
          subtitle: Text(
            minor
                ? tr(
                    'Players under 18 are not shown in search. Teams can still add you.',
                  )
                : p.ageGroup == null
                ? tr('Choose your age group first.')
                : tr(
                    'Teams near you can find you. Your phone number stays private.',
                  ),
          ),
          value: p.searchable,
          onChanged: p.ageGroup == null || minor
              ? null
              : (on) {
                  p.discoverable = on;
                  onChanged();
                },
        ),
      ],
    );
  }
}

/// Days down the side, parts of the day across. Tapping a cell turns that
/// slot on or off in [selected].
class AvailabilityGrid extends StatelessWidget {
  const AvailabilityGrid({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<WeeklySlot> selected;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox.shrink(),
            for (final s in DaySlot.values)
              Center(child: Text(daySlotLabel(s), style: small)),
          ],
        ),
        for (var day = 1; day <= 7; day++)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(dayShortLabel(day)),
              ),
              for (final s in DaySlot.values)
                Checkbox(
                  value: selected.contains(WeeklySlot(day, s)),
                  onChanged: (on) {
                    final slot = WeeklySlot(day, s);
                    on == true ? selected.add(slot) : selected.remove(slot);
                    onChanged();
                  },
                ),
            ],
          ),
      ],
    );
  }
}
