import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/core/data/firestore_read.dart';
import 'package:cricket_app/features/players/domain/player.dart';

// ---------------------------------------------------------------------------
// Finder posts (Step 15): "need players" and "looking for a team".
// ---------------------------------------------------------------------------

enum PostType {
  /// A team is short of players for a match.
  needPlayers,

  /// A player wants a team to play with.
  lookingForTeam,
}

/// Limits shared by the app and `firestore.rules`.
abstract final class PostLimits {
  static const noteLength = 300;
  static const messageLength = 300;
  static const maxPlayersNeeded = 11;

  /// Posts can be made for a date up to this many days ahead.
  static const daysAhead = 30;
}

/// True when [text] looks like it has a phone number in it. Contact happens
/// through replies, so numbers are kept out of public posts (the security
/// rules check the same).
bool hasPhoneNumber(String text) =>
    RegExp(r'[0-9]{10}').hasMatch(text.replaceAll(RegExp(r'[ ()+.-]'), ''));

T? _byName<T extends Enum>(List<T> values, Object? name) =>
    name is String ? values.asNameMap()[name] : null;

DateTime _date(Object? v) =>
    v is Timestamp ? v.toDate() : DateTime.fromMillisecondsSinceEpoch(0);

/// A post in `posts/{id}`. Shown until [expiresAt], the end of the match
/// day, or until its author closes it (which moves [expiresAt] to now).
class Post {
  Post({
    required this.id,
    required this.type,
    required this.authorId,
    required this.authorName,
    this.teamId,
    this.teamName = '',
    this.locality = '',
    this.geohash5 = '',
    required this.date,
    this.slot = DaySlot.morning,
    this.format,
    this.skill,
    this.playersNeeded = 0,
    this.note = '',
    this.closed = false,
    DateTime? expiresAt,
    this.createdAt,
  }) : expiresAt = expiresAt ?? endOfDay(date);

  final String id;
  final PostType type;
  final String authorId;
  String authorName;

  /// The team that needs players (only for [PostType.needPlayers]).
  final String? teamId;
  String teamName;

  /// Where the match is, or where the player is (like player profiles:
  /// an area name and a 5 km geohash, never an exact position).
  String locality;
  String geohash5;

  /// The day of the match, or the day the player is free.
  DateTime date;
  DaySlot slot;
  CricketFormat? format;
  SkillLevel? skill;

  /// How many players the team needs (only for [PostType.needPlayers]).
  int playersNeeded;
  String note;
  bool closed;
  DateTime expiresAt;
  final DateTime? createdAt;

  /// Team name for "need players", the player's name otherwise.
  String get title => type == PostType.needPlayers ? teamName : authorName;

  bool isOpen(DateTime now) => !closed && expiresAt.isAfter(now);

  /// Midnight at the end of [day], when a post for that day stops showing.
  static DateTime endOfDay(DateTime day) =>
      DateTime(day.year, day.month, day.day + 1);

  Map<String, dynamic> toMap() => {
    'type': type.name,
    'authorId': authorId,
    'authorName': authorName,
    'teamId': teamId,
    'teamName': teamName,
    'locality': locality,
    'geohash5': geohash5,
    'date': Timestamp.fromDate(date),
    'slot': slot.name,
    'format': format?.name,
    'skill': skill?.name,
    'playersNeeded': type == PostType.needPlayers ? playersNeeded : 0,
    'note': note,
    'closed': closed,
    'expiresAt': Timestamp.fromDate(expiresAt),
  };

  static Post fromDoc(Doc doc) => fromMap(doc.id, doc.data() ?? {});

  static Post fromMap(String id, Map<String, dynamic> m) => Post(
    id: id,
    type: _byName(PostType.values, m['type']) ?? PostType.needPlayers,
    authorId: m['authorId'] as String? ?? '',
    authorName: m['authorName'] as String? ?? '',
    teamId: m['teamId'] as String?,
    teamName: m['teamName'] as String? ?? '',
    locality: m['locality'] as String? ?? '',
    geohash5: m['geohash5'] as String? ?? '',
    date: _date(m['date']),
    slot: _byName(DaySlot.values, m['slot']) ?? DaySlot.morning,
    format: _byName(CricketFormat.values, m['format']),
    skill: _byName(SkillLevel.values, m['skill']),
    playersNeeded: readInt(m['playersNeeded']),
    note: m['note'] as String? ?? '',
    closed: m['closed'] == true,
    expiresAt: _date(m['expiresAt']),
    createdAt: m['createdAt'] is Timestamp
        ? (m['createdAt'] as Timestamp).toDate()
        : null,
  );
}

enum ReplyStatus { sent, accepted, declined }

/// A reply in `posts/{postId}/replies/{uid}`: one per person and post. Only
/// the person who replied and the post's author (and the team's admins) can
/// read it. Phone numbers are never shared; people meet through the post.
class PostReply {
  PostReply({
    required this.uid,
    required this.postId,
    required this.name,
    this.message = '',
    this.teamId,
    this.teamName = '',
    this.status = ReplyStatus.sent,
    this.answer = '',
    required this.postType,
    required this.postTitle,
    required this.postDate,
    this.createdAt,
  });

  /// The person who replied; also the document id.
  final String uid;
  final String postId;
  String name;
  String message;

  /// The team offering a place (replies to "looking for a team").
  String? teamId;
  String teamName;
  ReplyStatus status;

  /// The post author's answer, shown to the person who replied.
  String answer;

  // A copy of the post's type, title and date, for the "My replies" list.
  final PostType postType;
  final String postTitle;
  final DateTime postDate;
  final DateTime? createdAt;

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'postId': postId,
    'name': name,
    'message': message,
    'teamId': teamId,
    'teamName': teamName,
    'status': status.name,
    'answer': answer,
    'postType': postType.name,
    'postTitle': postTitle,
    'postDate': Timestamp.fromDate(postDate),
  };

  static PostReply fromDoc(Doc doc) => fromMap(doc.id, doc.data() ?? {});

  static PostReply fromMap(String id, Map<String, dynamic> m) => PostReply(
    uid: id,
    postId: m['postId'] as String? ?? '',
    name: m['name'] as String? ?? '',
    message: m['message'] as String? ?? '',
    teamId: m['teamId'] as String?,
    teamName: m['teamName'] as String? ?? '',
    status: _byName(ReplyStatus.values, m['status']) ?? ReplyStatus.sent,
    answer: m['answer'] as String? ?? '',
    postType: _byName(PostType.values, m['postType']) ?? PostType.needPlayers,
    postTitle: m['postTitle'] as String? ?? '',
    postDate: _date(m['postDate']),
    createdAt: m['createdAt'] is Timestamp
        ? (m['createdAt'] as Timestamp).toDate()
        : null,
  );
}
