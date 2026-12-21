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
          .limit(30)
          .get();
      result.addAll(snap.docs.map(Player.fromDoc));
    }
    result.sort((a, b) => ids.indexOf(a.id).compareTo(ids.indexOf(b.id)));
    return result;
  }

  /// Finds a player by exact phone number, or by name starting with [query].
  ///
  /// Phone numbers are never stored on player profiles. A private lookup,
  /// `phoneIndex/{number}`, can be read one number at a time but not listed,
  /// so nobody can collect everyone's numbers.
  Future<List<Player>> searchPlayers(String query) async {
    final q = query.trim();
    if (q.isEmpty) return [];
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length >= 10) {
      final entry = await _db.doc('phoneIndex/${normalisePhone(digits)}').get();
      final id = entry.data()?['playerId'] as String?;
      if (id == null) return [];
      final doc = await _players.doc(id).get();
      return doc.exists ? [Player.fromDoc(doc)] : [];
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
      role: role,
      createdBy: _uid,
    );
    final number = normalisePhone(phone);
    final batch = _db.batch();
    batch.set(doc, player.toMap());
    if (number.length == 10) {
      final entry = _db.doc('phoneIndex/$number');
      // Don't take over a number that already belongs to someone.
      final existing = await entry.get();
      if (!existing.exists) {
        batch.set(entry, {'playerId': doc.id, 'createdBy': _uid});
      }
    }
    await batch.commit();
    return player;
  }

  Future<void> updatePlayer(Player p) => _players.doc(p.id).set({
    ...p.toMap(),
    // Older profiles kept the number here; remove it.
    'phone': FieldValue.delete(),
  }, SetOptions(merge: true));

  /// The last 10 digits of a phone number.
  static String normalisePhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }
}
