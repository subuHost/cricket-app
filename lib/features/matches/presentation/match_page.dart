import 'package:cricket_app/core/providers.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/features/matches/application/match_providers.dart';
import 'package:share_plus/share_plus.dart';

import 'package:cricket_app/app/config.dart';
import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/notifications/data/notifications.dart';
import 'package:cricket_app/features/streaming/presentation/camera_page.dart';
import 'package:cricket_app/features/export/presentation/share_pdf.dart';
import 'package:cricket_app/features/streaming/presentation/video_sync.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/export/presentation/share_pdf.dart';
import 'package:cricket_app/features/matches/presentation/commentary_page.dart';
import 'package:cricket_app/features/matches/presentation/match_setup_page.dart';
import 'package:cricket_app/features/matches/presentation/scorecard_view.dart';
import 'package:cricket_app/features/matches/presentation/scoring_page.dart';
import 'package:cricket_app/features/matches/presentation/share_card_page.dart';
import 'package:cricket_app/features/matches/presentation/sponsor_editor.dart';

/// The hub for one match: live scorecard for everyone, plus the right
/// buttons for the organiser, scorer and camera phones.
class MatchPage extends StatefulWidget {
  const MatchPage({super.key, required this.matchId, this.askRole = false});

  final String matchId;

  /// True when opened through "Join with code", to ask which role to join as.
  final bool askRole;

  @override
  State<MatchPage> createState() => _MatchPageState();
}

class _MatchPageState extends State<MatchPage> {
  final _uid = AuthService.instance.uid!;
  bool _askedRole = false;

  Future<void> _chooseRole(CricketMatch m) async {
    final role = await showModalBottomSheet<MemberRole>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                m.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit_note),
              title: Text(tr('Scorer')),
              subtitle: const Text(
                'Score balls from this phone (needs approval)',
              ),
              onTap: () => Navigator.pop(context, MemberRole.scorer),
            ),
            ListTile(
              leading: const Icon(Icons.videocam),
              title: Text(tr('Camera')),
              subtitle: const Text('Stream video to YouTube (needs approval)'),
              onTap: () => Navigator.pop(context, MemberRole.camera),
            ),
            ListTile(
              leading: const Icon(Icons.visibility),
              title: Text(tr('Viewer')),
              subtitle: const Text('Follow the live score'),
              onTap: () => Navigator.pop(context, MemberRole.viewer),
            ),
          ],
        ),
      ),
    );
    if (role == null || !mounted) return;
    await runSafely(
      context,
      () => context.read(matchRepositoryProvider).requestJoin(m.id, role),
    );
  }

  void _share(CricketMatch m) {
    final live = m.live;
    final score = live.isEmpty
        ? ''
        : '${live['battingTeam']} ${live['runs']}/${live['wickets']} (${live['overs']})\n';
    final yt = m.youtubeUrl.isEmpty ? '' : 'Watch live: ${m.youtubeUrl}\n';
    SharePlus.instance.share(
      ShareParams(
        text:
            '🏏 ${m.title}\n$score${yt}Live score: ${AppConfig.scorecardUrl(m.id)}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<CricketMatch?>(
      provider: matchProvider(widget.matchId),
      builder: (context, m) {
        if (m == null) {
          return const Scaffold(body: EmptyState('Match not found'));
        }
        return Consumer(
          builder: (context, ref, _) {
            final membership = ref.watch(myMembershipProvider(m.id));
            final member = membership.value;
            final isOwner = m.ownerId == _uid;
            if (widget.askRole &&
                !_askedRole &&
                !isOwner &&
                membership.hasValue &&
                member == null) {
              _askedRole = true;
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _chooseRole(m),
              );
            }
            return _build(context, m, member, isOwner);
          },
        );
      },
    );
  }

  Widget _build(
    BuildContext context,
    CricketMatch m,
    MatchMember? member,
    bool isOwner,
  ) {
    final approved = member?.approved == true;
    final canScore = isOwner || (approved && member!.role == MemberRole.scorer);
    final canFilm = isOwner || (approved && member!.role == MemberRole.camera);
    final isActiveScorer = m.activeScorerUid == _uid;
    final live = m.status == MatchStatus.live;

    return Scaffold(
      appBar: AppBar(
        title: Text(m.title),
        actions: [
          FollowButton(topic: Notifications.matchTopic(m.id)),
          PopupMenuButton<String>(
            tooltip: tr('Share on WhatsApp'),
            icon: const Icon(Icons.share),
            onSelected: (v) => switch (v) {
              'image' => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ShareCardPage(match: m)),
              ),
              'pdf' => shareScorecardPdf(context, m),
              _ => _share(m),
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'image',
                child: Text(tr('Share scorecard picture')),
              ),
              if (((m.scorecard['innings'] as List?) ?? const []).isNotEmpty)
                PopupMenuItem(
                  value: 'pdf',
                  child: Text(tr('Share scorecard PDF')),
                ),
              PopupMenuItem(value: 'link', child: Text(tr('Share live link'))),
            ],
          ),
          if (isOwner)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'abandon') {
                  await runSafely(
                    context,
                    () => context
                        .read(matchRepositoryProvider)
                        .abandonMatch(m.id),
                  );
                } else if (v == 'sponsor') {
                  await editMatchSponsor(context, m);
                } else if (v == 'overlay') {
                  await Clipboard.setData(
                    ClipboardData(text: AppConfig.overlayUrl(m.id)),
                  );
                  if (context.mounted) {
                    showMessage(context, 'Overlay link copied');
                  }
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'sponsor', child: Text(tr('Sponsor'))),
                const PopupMenuItem(
                  value: 'overlay',
                  child: Text('Copy OBS overlay link'),
                ),
                const PopupMenuItem(
                  value: 'abandon',
                  child: Text('Abandon match'),
                ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: const BannerAdBox(),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (m.status == MatchStatus.scheduled || live)
            if (isOwner || approved) _CodeCard(code: m.code),
          if (member != null && !member.approved)
            Card(
              margin: const EdgeInsets.all(16),
              child: ListTile(
                leading: const Icon(Icons.hourglass_top),
                title: Text(tr('Waiting for the organiser to approve you.')),
              ),
            ),
          if (isOwner) _JoinRequests(matchId: m.id),
          _Actions(
            children: [
              if (isOwner && m.status == MatchStatus.scheduled)
                FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => MatchSetupPage(match: m)),
                  ),
                  icon: const Icon(Icons.play_arrow),
                  label: Text(tr('Start match')),
                ),
              if (live && canScore && isActiveScorer)
                FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ScoringPage(matchId: m.id),
                    ),
                  ),
                  icon: const Icon(Icons.edit_note),
                  label: Text(tr('Scorer')),
                ),
              if (live && canScore && !isActiveScorer)
                OutlinedButton.icon(
                  onPressed: () async {
                    final ok = await runSafely(
                      context,
                      () => context
                          .read(matchRepositoryProvider)
                          .takeOverScoring(m.id),
                    );
                    if (ok && context.mounted) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ScoringPage(matchId: m.id),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.swap_horiz),
                  label: Text(tr('Take over scoring')),
                ),
              if (live || m.status == MatchStatus.completed)
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CommentaryPage(matchId: m.id),
                    ),
                  ),
                  icon: const Icon(Icons.record_voice_over),
                  label: Text(tr('Commentary')),
                ),
              if ((live || m.status == MatchStatus.scheduled) && canFilm)
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CameraPage(matchId: m.id),
                    ),
                  ),
                  icon: const Icon(Icons.videocam),
                  label: Text(tr('Camera')),
                ),
              if (!isOwner &&
                  member == null &&
                  (live || m.status == MatchStatus.scheduled))
                OutlinedButton.icon(
                  onPressed: () => _chooseRole(m),
                  icon: const Icon(Icons.group_add),
                  label: Text(tr('Join')),
                ),
            ],
          ),
          if (m.youtubeUrl.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => SharePlus.instance.share(
                      ShareParams(uri: Uri.parse(m.youtubeUrl)),
                    ),
                    icon: const Icon(Icons.smart_display, color: Colors.red),
                    label: Text(tr('Watch on YouTube')),
                  ),
                  // Lines up each ball with the video (Step 24).
                  if (canFilm || isActiveScorer)
                    OutlinedButton.icon(
                      onPressed: () => VideoSyncDialog.show(context, m),
                      icon: Icon(
                        m.streamStartAt == null
                            ? Icons.sync_problem
                            : Icons.sync,
                      ),
                      label: Text(tr('Video sync')),
                    ),
                ],
              ),
            ),
          SponsorBanner(
            name: m.sponsorName,
            text: m.sponsorText,
            logoId: m.sponsorLogoId,
          ),
          PlayerOfMatchCard(match: m),
          ScorecardView(match: m),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Wrap(spacing: 12, runSpacing: 12, children: children),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      color: scheme.primaryContainer,
      child: ListTile(
        title: Text(tr('Match code')),
        subtitle: Text(
          code,
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(letterSpacing: 6, fontWeight: FontWeight.bold),
        ),
        trailing: IconButton(
          icon: const Icon(Icons.copy),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) showMessage(context, 'Code copied');
          },
        ),
      ),
    );
  }
}

/// Pending scorer / camera requests, shown to the organiser.
class _JoinRequests extends StatelessWidget {
  const _JoinRequests({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, _) {
        final members =
            ref.watch(matchMembersProvider(matchId)).value ?? const [];
        final pending = members.where((m) => !m.approved).toList();
        final helpers = members
            .where((m) => m.approved && m.role != MemberRole.viewer)
            .toList();
        if (pending.isEmpty && helpers.isEmpty) return const SizedBox.shrink();
        return Card(
          margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            children: [
              for (final p in pending)
                ListTile(
                  leading: Icon(
                    p.role == MemberRole.camera
                        ? Icons.videocam
                        : Icons.edit_note,
                  ),
                  title: Text(p.name),
                  subtitle: Text(
                    'Wants to join as ${p.role == MemberRole.camera ? tr('Camera') : tr('Scorer')}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: tr('Reject'),
                        icon: const Icon(Icons.close),
                        onPressed: () => context
                            .read(matchRepositoryProvider)
                            .setMemberApproved(matchId, p.uid, false),
                      ),
                      IconButton.filled(
                        tooltip: tr('Approve'),
                        icon: const Icon(Icons.check),
                        onPressed: () => context
                            .read(matchRepositoryProvider)
                            .setMemberApproved(matchId, p.uid, true),
                      ),
                    ],
                  ),
                ),
              for (final h in helpers)
                ListTile(
                  dense: true,
                  leading: Icon(
                    h.role == MemberRole.camera
                        ? Icons.videocam
                        : Icons.edit_note,
                  ),
                  title: Text(h.name),
                  subtitle: Text(
                    h.role == MemberRole.camera ? tr('Camera') : tr('Scorer'),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove',
                    icon: const Icon(Icons.person_remove),
                    onPressed: () => context
                        .read(matchRepositoryProvider)
                        .setMemberApproved(matchId, h.uid, false),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Bell button: get alerts for this match or tournament.
class FollowButton extends StatefulWidget {
  const FollowButton({super.key, required this.topic});

  final String topic;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  bool? _following;

  @override
  void initState() {
    super.initState();
    Notifications.instance.isFollowing(widget.topic).then((v) {
      if (mounted) setState(() => _following = v);
    });
  }

  Future<void> _toggle() async {
    final n = Notifications.instance;
    if (_following == true) {
      await n.unfollow(widget.topic);
      if (mounted) setState(() => _following = false);
      return;
    }
    final ok = await runSafely(context, () async {
      final allowed = await n.follow(widget.topic);
      if (!allowed) throw 'Allow notifications for this app in phone settings.';
    });
    if (ok && mounted) {
      setState(() => _following = true);
      showMessage(context, tr('You will get alerts for wickets and results.'));
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tr('Get alerts'),
    onPressed: _following == null ? null : _toggle,
    icon: Icon(
      _following == true
          ? Icons.notifications_active
          : Icons.notifications_none,
    ),
  );
}

/// Player of the match, shown once the match is finished.
class PlayerOfMatchCard extends StatelessWidget {
  const PlayerOfMatchCard({super.key, required this.match});

  final CricketMatch match;

  @override
  Widget build(BuildContext context) {
    final potm = match.awards['playerOfMatch'] as Map?;
    if (potm == null) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      color: const Color(0xFFFEF3C7),
      child: ListTile(
        leading: const Icon(Icons.emoji_events, color: Color(0xFFB45309)),
        title: Text('${potm['name']}'),
        subtitle: Text(
          '${tr('Player of the match')} · ${potm['points']} MVP pts',
        ),
      ),
    );
  }
}
