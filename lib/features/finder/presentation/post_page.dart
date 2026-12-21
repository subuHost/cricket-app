import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/finder/application/post_providers.dart';
import 'package:cricket_app/features/finder/presentation/finder_page.dart';
import 'package:cricket_app/features/players/presentation/profile_page.dart';
import 'package:cricket_app/features/teams/application/team_providers.dart';
import 'package:cricket_app/features/teams/presentation/teams_page.dart';

/// One post: its details, and either the replies (for its author and the
/// team's admins) or the signed-in person's own reply.
class PostPage extends ConsumerWidget {
  const PostPage({super.key, required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = AuthService.instance.uid;
    final post = ref.watch(postProvider(postId)).value;
    final isAuthor = post != null && post.authorId == uid;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Post')),
        actions: [
          if (isAuthor)
            PopupMenuButton<String>(
              onSelected: (v) => _authorAction(context, post, v),
              itemBuilder: (_) => [
                if (post.isOpen(DateTime.now()))
                  PopupMenuItem(value: 'close', child: Text(tr('Close post'))),
                PopupMenuItem(value: 'delete', child: Text(tr('Delete post'))),
              ],
            ),
        ],
      ),
      body: AsyncView<Post?>(
        provider: postProvider(postId),
        builder: (context, post) {
          if (post == null) {
            return EmptyState(tr('This post was deleted.'));
          }
          final teams = ref.watch(myTeamsProvider).value ?? const <Team>[];
          final manages =
              post.authorId == uid ||
              (post.teamId != null &&
                  teams.any((t) => t.id == post.teamId && t.isAdmin(uid)));
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              _PostDetails(post: post),
              if (manages)
                _RepliesSection(post: post)
              else
                _MyReplySection(post: post),
            ],
          );
        },
      ),
    );
  }

  Future<void> _authorAction(BuildContext context, Post post, String v) async {
    final repo = context.read(postRepositoryProvider);
    if (v == 'close') {
      await runSafely(context, () => repo.closePost(post.id));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Delete post')),
        content: Text(tr('The post and all its replies will be deleted.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Delete post')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (await runSafely(context, () => repo.deletePost(post.id)) &&
        context.mounted) {
      Navigator.pop(context);
    }
  }
}

class _PostDetails extends StatelessWidget {
  const _PostDetails({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final p = post;
    final text = Theme.of(context).textTheme;
    final open = p.isOpen(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: Icon(postTypeIcon(p.type), size: 32),
          title: Text(postHeadline(p), style: text.titleLarge),
          subtitle: Text(
            '${dayLabel(p.date)} · ${daySlotLabel(p.slot)}'
            '${open ? '' : ' · ${tr('Closed')}'}',
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final t in [
                if (p.locality.isNotEmpty) p.locality,
                if (p.format != null) formatLabel(p.format!),
                if (p.skill != null) skillLabel(p.skill!),
              ])
                Chip(label: Text(t), visualDensity: VisualDensity.compact),
            ],
          ),
        ),
        if (p.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(p.note),
          ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text(
            p.type == PostType.needPlayers
                ? tr('Team page')
                : tr('Player profile'),
          ),
          subtitle: Text(p.title),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => p.type == PostType.needPlayers
                  ? TeamPage(teamId: p.teamId!)
                  : PlayerPage(playerId: p.authorId),
            ),
          ),
        ),
      ],
    );
  }
}

/// Replies to the post, for its author and the team's admins.
class _RepliesSection extends StatelessWidget {
  const _RepliesSection({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(tr('Replies')),
        AsyncView<List<PostReply>>(
          provider: postRepliesProvider(post.id),
          builder: (context, replies) => replies.isEmpty
              ? ListTile(title: Text(tr('No replies yet.')))
              : Column(
                  children: [
                    for (final r in replies) _ReplyTile(post: post, reply: r),
                  ],
                ),
        ),
      ],
    );
  }
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile({required this.post, required this.reply});

  final Post post;
  final PostReply reply;

  Future<void> _answer(BuildContext context, ReplyStatus status) async {
    final text = await _askText(
      context,
      title: status == ReplyStatus.accepted
          ? tr('Accept')
          : tr('Not this time'),
      label: tr('Message (optional)'),
      hint: status == ReplyStatus.accepted ? tr('Where and when to meet') : '',
    );
    if (text == null || !context.mounted) return;
    await runSafely(
      context,
      () => context
          .read(postRepositoryProvider)
          .answer(post.id, reply.uid, status: status, answer: text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = reply;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(
              r.teamName.isEmpty ? r.name : '${r.teamName} (${r.name})',
            ),
            subtitle: Text(
              [
                if (r.message.isNotEmpty) r.message,
                replyStatusLabel(r.status),
                if (r.answer.isNotEmpty) '${tr('You said')}: ${r.answer}',
              ].join('\n'),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => r.teamId != null
                    ? TeamPage(teamId: r.teamId!)
                    : PlayerPage(playerId: r.uid),
              ),
            ),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              if (r.status != ReplyStatus.declined)
                TextButton(
                  onPressed: () => _answer(context, ReplyStatus.declined),
                  child: Text(tr('Not this time')),
                ),
              if (r.status != ReplyStatus.accepted)
                FilledButton.tonal(
                  onPressed: () => _answer(context, ReplyStatus.accepted),
                  child: Text(tr('Accept')),
                ),
              const SizedBox(width: 8),
            ],
          ),
        ],
      ),
    );
  }
}

/// The signed-in person's reply, or a button to reply.
class _MyReplySection extends ConsumerWidget {
  const _MyReplySection({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = post.isOpen(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(tr('Your reply')),
        AsyncView<PostReply?>(
          provider: myReplyProvider(post.id),
          builder: (context, mine) {
            if (mine == null) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: open
                    ? FilledButton.icon(
                        onPressed: () => replyFlow(context, ref, post),
                        icon: const Icon(Icons.reply),
                        label: Text(
                          post.type == PostType.needPlayers
                              ? tr('I can play')
                              : tr('Offer a place in my team'),
                        ),
                      )
                    : Text(tr('This post is closed.')),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  title: Text(replyStatusLabel(mine.status)),
                  subtitle: Text(
                    [
                      if (mine.message.isNotEmpty)
                        '${tr('You said')}: ${mine.message}',
                      if (mine.answer.isNotEmpty)
                        '${tr('Answer')}: ${mine.answer}',
                    ].join('\n'),
                  ),
                ),
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => runSafely(
                        context,
                        () => context
                            .read(postRepositoryProvider)
                            .withdrawReply(post.id),
                      ),
                      child: Text(tr('Withdraw reply')),
                    ),
                    if (open)
                      TextButton(
                        onPressed: () =>
                            replyFlow(context, ref, post, current: mine),
                        child: Text(tr('Change reply')),
                      ),
                    const SizedBox(width: 8),
                  ],
                ),
              ],
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            tr(
              'Only the person who posted can see your reply. Phone numbers are never shared.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

/// Sends or changes a reply. "Need players" replies need an adult profile;
/// "looking for a team" replies can name one of the person's teams.
Future<void> replyFlow(
  BuildContext context,
  WidgetRef ref,
  Post post, {
  PostReply? current,
}) async {
  final uid = AuthService.instance.uid!;
  final repo = context.read(postRepositoryProvider);
  String? teamId = current?.teamId;
  if (post.type == PostType.needPlayers) {
    final me = await context.read(playerRepositoryProvider).player(uid).first;
    final group = me?.ageGroup;
    if (group == null || group.isMinor) {
      if (context.mounted) {
        showMessage(
          context,
          group == null
              ? tr('Set your age group in your profile first.')
              : tr(
                  'Players under 18 can\'t reply here. Ask a team to add you instead.',
                ),
        );
      }
      return;
    }
  } else {
    final teams = [
      for (final t in ref.read(myTeamsProvider).value ?? const <Team>[])
        if (t.isAdmin(uid)) t,
    ];
    if (teams.isNotEmpty) {
      if (!context.mounted) return;
      final picked = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(tr('Which team?')),
          children: [
            for (final t in teams)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, t.id),
                child: Text(t.name),
              ),
          ],
        ),
      );
      if (picked == null) return;
      teamId = picked;
    }
  }
  if (!context.mounted) return;
  final message = await _askText(
    context,
    title: post.type == PostType.needPlayers
        ? tr('I can play')
        : tr('Offer a place in my team'),
    label: tr('Message (optional)'),
    hint: post.type == PostType.needPlayers
        ? tr('Your role, for example opening batter')
        : tr('When your team plays'),
    initial: current?.message ?? '',
  );
  if (message == null || !context.mounted) return;
  final teams = ref.read(myTeamsProvider).value ?? const <Team>[];
  final team = teams.where((t) => t.id == teamId).firstOrNull;
  await runSafely(
    context,
    () => repo.reply(
      post,
      name: AuthService.instance.profile?.name ?? '',
      message: message,
      teamId: team?.id,
      teamName: team?.name ?? '',
    ),
  );
}

/// A short text, at most 300 characters and without phone numbers. Returns
/// null when cancelled.
Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String label,
  String hint = '',
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _TextDialog(title: title, label: label, hint: hint, initial: initial),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.hint,
    required this.initial,
  });

  final String title;
  final String label;
  final String hint;
  final String initial;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          maxLength: PostLimits.messageLength,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: widget.hint.isEmpty ? null : widget.hint,
          ),
          validator: (v) =>
              hasPhoneNumber(v ?? '') ? tr('Remove the phone number.') : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Cancel')),
        ),
        FilledButton(
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _controller.text.trim());
            }
          },
          child: Text(tr('Send')),
        ),
      ],
    );
  }
}
