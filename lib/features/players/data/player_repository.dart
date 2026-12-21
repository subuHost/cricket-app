import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/features/players/domain/player.dart';

/// Reads and writes player profiles.
///
/// Screens get it from `playerRepositoryProvider`; tests can pass a
/// fake that `implements PlayerRepository`.
class PlayerRepository {
  PlayerRepository(this._db, this._currentUid);

  final FirebaseFirestore _db;
  final String? Function() _currentUid;

  String get _uid => _currentUid()!;
  CollectionReference<Map<String, dynamic>> get _players =>
      _db.collection('players');

  Stream<Player?> player(String id) => _players
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Player.fromDoc(d) : null);

  /// Loads several players at once (Firestore allows 30 ids per query).
  Future<List<Player>> playersByIds(List<String> ids) async {
    final result = <Player>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, min(i + 30, ids.length));
      final snap = await _players
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      result.addAll(snap.docs.map(Player.fromDoc));
    }
    result.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
    return result;
  }

  /// Finds a player by exact phone number, or by name starting with [query].
  Future<List<Player>> searchPlayers(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) {
      final snap = await _players
          .where('phone', isEqualTo: _normalisePhone(digits))
          .limit(10)
          .get();
      return snap.docs.map(Player.fromDoc).toList();
    }
    final lower = q.toLowerCase();
    final snap = await _players
        .where('nameLower', isGreaterThanOrEqualTo: lower)
        .where('nameLower', isLessThan: '$lower\uf8ff')
        .limit(20)
        .get();
    return snap.docs.map(Player.fromDoc).toList();
  }

  Future<Player> createPlayer({
    required String name,
    required String phone,
    PlayingRole role = PlayingRole.batter,
  }) async {
    final doc = _players.doc();
    final player = Player(
      id: doc.id,
      name: name.trim(),
      phone: _normalisePhone(phone),
      role: role,
      createdBy: _uid,
    );
    await doc.set(player.toMap());
    return player;
  }

  Future<void> updatePlayer(Player p) =>
      _players.doc(p.id).set(p.toMap(), SetOptions(merge: true));

  static String _normalisePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }
}
