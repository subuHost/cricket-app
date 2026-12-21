import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/area_picker.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/teams/application/team_providers.dart';

/// Form for a "need players" or "looking for a team" post.
class NewPostPage extends ConsumerStatefulWidget {
  const NewPostPage({super.key, required this.type});

  final PostType type;

  @override
  ConsumerState<NewPostPage> createState() => _NewPostPageState();
}

class _NewPostPageState extends ConsumerState<NewPostPage> {
  final _form = GlobalKey<FormState>();
  final _note = TextEditingController();
  late final Post _post = Post(
    id: '',
    type: widget.type,
    authorId: AuthService.instance.uid ?? '',
    authorName: AuthService.instance.profile?.name ?? '',
    date: DateUtils.dateOnly(DateTime.now()),
    slot: DaySlot.morning,
    playersNeeded: 1,
  );
  Team? _team;
  Player? _me;
  bool _busy = false;

  bool get _needPlayers => widget.type == PostType.needPlayers;

  @override
  void initState() {
    super.initState();
    final uid = AuthService.instance.uid;
    if (uid == null) return;
    context.read(playerRepositoryProvider).player(uid).first.then((p) {
      if (p == null || !mounted) return;
      setState(() {
        _me = p;
        if (!_needPlayers) {
          _post
            ..locality = p.locality
            ..geohash5 = p.geohash5
            ..skill = p.skill
            ..format = p.formats.firstOrNull;
        }
      });
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _pickTeam(Team? t) => setState(() {
    _team = t;
    if (t != null && t.geohash5.isNotEmpty) {
      _post
        ..locality = t.locality
        ..geohash5 = t.geohash5;
    }
  });

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final d = await showDatePicker(
      context: context,
      initialDate: _post.date,
      firstDate: today,
      lastDate: today.add(const Duration(days: PostLimits.daysAhead)),
    );
    if (d != null) setState(() => _post.date = d);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_needPlayers && _team == null) {
      showMessage(context, tr('Choose your team.'));
      return;
    }
    setState(() => _busy = true);
    _post
      ..note = _note.text.trim()
      ..expiresAt = Post.endOfDay(_post.date);
    final draft = Post.fromMap('', {
      ..._post.toMap(),
      'teamId': _team?.id,
      'teamName': _team?.name ?? '',
    });
    final ok = await runSafely(
      context,
      () => context.read(postRepositoryProvider).createPost(draft),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      showMessage(context, tr('Posted. Replies will show on your post.'));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = AuthService.instance.uid;
    final adult = _me?.ageGroup != null && !_me!.ageGroup!.isMinor;
    if (!_needPlayers && _me != null && !adult) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('I am looking for a team'))),
        body: EmptyState(
          _me!.ageGroup == null
              ? tr('Set your age group in your profile first.')
              : tr(
                  'Players under 18 can\'t post here. Ask a team to add you instead.',
                ),
          icon: Icons.info_outline,
        ),
      );
    }
    final teams = ref.watch(myTeamsProvider).value ?? const <Team>[];
    final adminTeams = [
      for (final t in teams)
        if (t.isAdmin(uid)) t,
    ];
    final p = _post;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _needPlayers
              ? tr('My team needs players')
              : tr('I am looking for a team'),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_needPlayers) ...[
              DropdownButtonFormField<String>(
                initialValue: _team?.id,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Team')),
                items: [
                  for (final t in adminTeams)
                    DropdownMenuItem(value: t.id, child: Text(t.name)),
                ],
                onChanged: (id) =>
                    _pickTeam(adminTeams.where((t) => t.id == id).firstOrNull),
              ),
              if (adminTeams.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(tr('Create a team first in the Teams tab.')),
                ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: p.playersNeeded,
                decoration: InputDecoration(labelText: tr('Players needed')),
                items: [
                  for (var n = 1; n <= PostLimits.maxPlayersNeeded; n++)
                    DropdownMenuItem(value: n, child: Text('$n')),
                ],
                onChanged: (v) => setState(() => p.playersNeeded = v!),
              ),
              const SizedBox(height: 12),
            ],
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text(_needPlayers ? tr('Match day') : tr('Free on')),
              subtitle: Text(dayLabel(p.date)),
              trailing: TextButton(
                onPressed: _pickDate,
                child: Text(tr('Change')),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final s in DaySlot.values)
                  ChoiceChip(
                    label: Text(daySlotLabel(s)),
                    selected: p.slot == s,
                    onSelected: (_) => setState(() => p.slot = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            AreaPicker(
              locality: p.locality,
              geohash5: p.geohash5,
              onChanged: (locality, geohash5) => setState(() {
                p
                  ..locality = locality
                  ..geohash5 = geohash5;
              }),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<CricketFormat?>(
              initialValue: p.format,
              decoration: InputDecoration(labelText: tr('Format')),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('Any'))),
                for (final f in CricketFormat.values)
                  DropdownMenuItem(value: f, child: Text(formatLabel(f))),
              ],
              onChanged: (v) => setState(() => p.format = v),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SkillLevel?>(
              initialValue: p.skill,
              decoration: InputDecoration(labelText: tr('Skill level')),
              items: [
                DropdownMenuItem(value: null, child: Text(tr('Any'))),
                for (final s in SkillLevel.values)
                  DropdownMenuItem(value: s, child: Text(skillLabel(s))),
              ],
              onChanged: (v) => setState(() => p.skill = v),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLength: PostLimits.noteLength,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: tr('Note'),
                hintText: _needPlayers
                    ? tr('Ground, time, overs, ball')
                    : tr('Your role and what you are looking for'),
                helperText: tr(
                  'Don\'t add phone numbers. People answer with a reply.',
                ),
              ),
              validator: (v) => hasPhoneNumber(v ?? '')
                  ? tr('Remove the phone number.')
                  : null,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: Text(tr('Post')),
            ),
          ],
        ),
      ),
    );
  }
}
