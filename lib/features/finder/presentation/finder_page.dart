import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/widgets/common.dart';
import 'package:cricket_app/features/finder/application/post_providers.dart';
import 'package:cricket_app/features/finder/presentation/new_post_page.dart';
import 'package:cricket_app/features/finder/presentation/post_page.dart';

/// The local cricket finder (Step 15): teams that need players, players
/// looking for a team, and the person's own posts and replies.
class FinderPage extends StatelessWidget {
  const FinderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Find cricket')),
          bottom: TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: tr('Need players')),
              Tab(text: tr('Looking for a team')),
              Tab(text: tr('Mine')),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => newPostFlow(context),
          icon: const Icon(Icons.add),
          label: Text(tr('New post')),
        ),
        body: const TabBarView(
          children: [
            _OpenPosts(type: PostType.needPlayers),
            _OpenPosts(type: PostType.lookingForTeam),
            _MinePage(),
          ],
        ),
      ),
    );
  }
}

class _OpenPosts extends StatelessWidget {
  const _OpenPosts({required this.type});

  final PostType type;

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Post>>(
      provider: openPostsProvider(type),
      builder: (context, posts) {
        final open = posts.where((p) => !p.closed).toList();
        if (open.isEmpty) {
          return EmptyState(
            type == PostType.needPlayers
                ? tr('No team needs players right now. Check again later.')
                : tr('Nobody is looking for a team right now.'),
            icon: Icons.search,
          );
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [for (final p in open) PostTile(post: p)],
        );
      },
    );
  }
}

class _MinePage extends StatelessWidget {
  const _MinePage();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 88),
      children: [
        SectionTitle(tr('My posts')),
        AsyncView<List<Post>>(
          provider: myPostsProvider,
          builder: (context, posts) => posts.isEmpty
              ? ListTile(title: Text(tr('You have not posted anything yet.')))
              : Column(children: [for (final p in posts) PostTile(post: p)]),
        ),
        SectionTitle(tr('My replies')),
        AsyncView<List<PostReply>>(
          provider: myRepliesProvider,
          builder: (context, replies) => replies.isEmpty
              ? ListTile(title: Text(tr('You have not replied to any post.')))
              : Column(
                  children: [
                    for (final r in replies)
                      ListTile(
                        leading: Icon(postTypeIcon(r.postType)),
                        title: Text('${r.postTitle} · ${dayLabel(r.postDate)}'),
                        subtitle: Text(
                          [
                            replyStatusLabel(r.status),
                            if (r.answer.isNotEmpty) r.answer,
                          ].join(' · '),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => openPost(context, r.postId),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// One post in a list.
class PostTile extends StatelessWidget {
  const PostTile({super.key, required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final p = post;
    final open = p.isOpen(DateTime.now());
    return ListTile(
      leading: Icon(postTypeIcon(p.type)),
      title: Text(postHeadline(p)),
      subtitle: Text(
        [
          '${dayLabel(p.date)} ${daySlotLabel(p.slot)}',
          if (p.locality.isNotEmpty) p.locality,
          if (p.format != null) formatLabel(p.format!),
          if (p.skill != null) skillLabel(p.skill!),
          if (!open) tr('Closed'),
        ].join(' · '),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => openPost(context, p.id),
    );
  }
}

void openPost(BuildContext context, String id) => Navigator.push(
  context,
  MaterialPageRoute(builder: (_) => PostPage(postId: id)),
);

IconData postTypeIcon(PostType t) => switch (t) {
  PostType.needPlayers => Icons.group_add,
  PostType.lookingForTeam => Icons.person_search,
};

/// "Tigers need 2 players" or "Ravi is looking for a team".
String postHeadline(Post p) => switch (p.type) {
  PostType.needPlayers =>
    p.playersNeeded == 1
        ? tr('{team} needs 1 player').replaceAll('{team}', p.teamName)
        : tr('{team} needs {n} players')
              .replaceAll('{team}', p.teamName)
              .replaceAll('{n}', '${p.playersNeeded}'),
  PostType.lookingForTeam => tr(
    '{name} is looking for a team',
  ).replaceAll('{name}', p.authorName),
};

String replyStatusLabel(ReplyStatus s) => switch (s) {
  ReplyStatus.sent => tr('Waiting for an answer'),
  ReplyStatus.accepted => tr('Accepted'),
  ReplyStatus.declined => tr('Not this time'),
};

/// Asks which kind of post to make, then opens the form.
Future<void> newPostFlow(BuildContext context) async {
  final type = await showModalBottomSheet<PostType>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(postTypeIcon(PostType.needPlayers)),
            title: Text(tr('My team needs players')),
            subtitle: Text(tr('For a match on a day you choose.')),
            onTap: () => Navigator.pop(ctx, PostType.needPlayers),
          ),
          ListTile(
            leading: Icon(postTypeIcon(PostType.lookingForTeam)),
            title: Text(tr('I am looking for a team')),
            subtitle: Text(tr('Teams near you can offer you a place.')),
            onTap: () => Navigator.pop(ctx, PostType.lookingForTeam),
          ),
        ],
      ),
    ),
  );
  if (type == null || !context.mounted) return;
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => NewPostPage(type: type)),
  );
}
