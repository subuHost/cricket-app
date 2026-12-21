import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/core/providers.dart';
import 'package:cricket_app/features/finder/domain/post.dart';

final openPostsProvider = StreamProvider.autoDispose
    .family<List<Post>, PostType>(
      (ref, type) => ref.watch(postRepositoryProvider).openPosts(type),
    );

final myPostsProvider = StreamProvider.autoDispose<List<Post>>(
  (ref) => ref.watch(postRepositoryProvider).myPosts(),
);

final myRepliesProvider = StreamProvider.autoDispose<List<PostReply>>(
  (ref) => ref.watch(postRepositoryProvider).myReplies(),
);

final postProvider = StreamProvider.autoDispose.family<Post?, String>(
  (ref, id) => ref.watch(postRepositoryProvider).post(id),
);

final postRepliesProvider = StreamProvider.autoDispose
    .family<List<PostReply>, String>(
      (ref, postId) => ref.watch(postRepositoryProvider).replies(postId),
    );

final myReplyProvider = StreamProvider.autoDispose.family<PostReply?, String>(
  (ref, postId) => ref.watch(postRepositoryProvider).myReply(postId),
);
