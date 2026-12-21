import 'package:cricket_app/core/providers.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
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
