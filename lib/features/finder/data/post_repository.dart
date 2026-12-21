import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/features/finder/domain/post.dart';

/// Reads and writes finder posts and their replies.
///
/// Screens get it from `postRepositoryProvider`; tests can pass a fake that
/// `implements PostRepository`.
class PostRepository {
  PostRepository(this._db, this._currentUid);

  final FirebaseFirestore _db;
  final String? Function() _currentUid;

  String get _uid => _currentUid()!;
  CollectionReference<Map<String, dynamic>> get _posts =>
      _db.collection('posts');
  CollectionReference<Map<String, dynamic>> _replies(String postId) =>
      _posts.doc(postId).collection('replies');

  /// Open posts of one type, soonest first. Closed and past posts are left
  /// out by `expiresAt` (closing a post moves it to now). Nearby filtering
  /// by distance comes in Step 16.
  Stream<List<Post>> openPosts(PostType type) => _posts
      .where('type', isEqualTo: type.name)
      .where('expiresAt', isGreaterThan: Timestamp.now())
      .orderBy('expiresAt')
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(Post.fromDoc).toList());

  /// The signed-in person's own posts, newest match day first.
  Stream<List<Post>> myPosts() => _posts
      .where('authorId', isEqualTo: _uid)
      .orderBy('expiresAt', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(Post.fromDoc).toList());

  Stream<Post?> post(String id) =>
      _posts.doc(id).snapshots().map((d) => d.exists ? Post.fromDoc(d) : null);

  Future<Post> createPost(Post draft) async {
    final doc = _posts.doc();
    await doc.set({
      ...draft.toMap(),
      'authorId': _uid,
      'closed': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return Post.fromMap(doc.id, {...draft.toMap(), 'authorId': _uid});
  }

  /// Hides the post from the lists; replies stay readable.
  Future<void> closePost(String id) =>
      _posts.doc(id).update({'closed': true, 'expiresAt': Timestamp.now()});

  /// Deletes the post. Replies are deleted first so none are left behind.
  Future<void> deletePost(String id) async {
    final replies = await _replies(id).limit(100).get();
    final batch = _db.batch();
    for (final r in replies.docs) {
      batch.delete(r.reference);
    }
    batch.delete(_posts.doc(id));
    await batch.commit();
  }

  /// Replies to a post, for its author (and the team's admins).
  Stream<List<PostReply>> replies(String postId) =>
      _replies(postId)
          .orderBy('createdAt')
          .limit(100)
          .snapshots()
          .map((s) => s.docs.map(PostReply.fromDoc).toList());

  /// The signed-in person's reply to a post, if any.
  Stream<PostReply?> myReply(String postId) =>
      _replies(postId)
          .doc(_uid)
          .snapshots()
          .map((d) => d.exists ? PostReply.fromDoc(d) : null);

  /// Everything the signed-in person replied to, newest first.
  Stream<List<PostReply>> myReplies() => _db
      .collectionGroup('replies')
      .where('uid', isEqualTo: _uid)
      .orderBy('createdAt', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(PostReply.fromDoc).toList());

  /// Sends or changes the signed-in person's reply. A changed reply needs
  /// the author's answer again.
  Future<void> reply(
    Post post, {
    required String name,
    required String message,
    String? teamId,
    String teamName = '',
  }) {
    final r = PostReply(
      uid: _uid,
      postId: post.id,
      name: name,
      message: message.trim(),
      teamId: teamId,
      teamName: teamName,
      postType: post.type,
      postTitle: post.title,
      postDate: post.date,
    );
    return _replies(post.id)
        .doc(_uid)
        .set({...r.toMap(), 'createdAt': FieldValue.serverTimestamp()});
  }

  Future<void> withdrawReply(String postId) =>
      _replies(postId).doc(_uid).delete();

  /// The post's author accepts or declines a reply, with a short answer
  /// such as where to meet.
  Future<void> answer(
    String postId,
    String replierUid, {
    required ReplyStatus status,
    String answer = '',
  }) =>
      _replies(postId)
          .doc(replierUid)
          .update({'status': status.name, 'answer': answer.trim()});
}
