import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:cricket_app/features/teams/domain/team.dart';

/// Reads and writes teams and squads.
///
/// Screens get it from `teamRepositoryProvider`; tests can pass a
/// fake that `implements TeamRepository`.
class TeamRepository {
  TeamRepository(this._db, this._currentUid);

  final FirebaseFirestore _db;
  final String? Function() _currentUid;

  String get _uid => _currentUid()!;
  CollectionReference<Map<String, dynamic>> get _teams =>
      _db.collection('teams');

  Stream<List<Team>> myTeams() => _teams
      .where('ownerId', isEqualTo: _uid)
      .limit(200)
      .snapshots()
      .map(
        (s) =>
            s.docs.map(Team.fromDoc).toList()
              ..sort((a, b) => a.name.compareTo(b.name)),
      );

  Stream<Team?> team(String id) =>
      _teams.doc(id).snapshots().map((d) => d.exists ? Team.fromDoc(d) : null);

  Future<List<Team>> teamsByIds(List<String> ids) async {
    final result = <Team>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, min(i + 30, ids.length));
      final snap = await _teams
          .where(FieldPath.documentId, whereIn: chunk)
          .get();
      result.addAll(snap.docs.map(Team.fromDoc));
    }
    return result;
  }

  Future<List<Team>> searchTeams(String query) async {
    final lower = query.trim().toLowerCase();
    if (lower.isEmpty) return [];
    final snap = await _teams
        .where('nameLower', isGreaterThanOrEqualTo: lower)
        .where('nameLower', isLessThan: '$lower\uf8ff')
        .limit(20)
        .get();
    return snap.docs.map(Team.fromDoc).toList();
  }

  Future<Team> createTeam({
    required String name,
    required String shortName,
    required String city,
    required int colorValue,
  }) async {
    final doc = _teams.doc();
    final team = Team(
      id: doc.id,
      name: name.trim(),
      shortName: shortName.trim().toUpperCase(),
      city: city.trim(),
      ownerId: _uid,
      colorValue: colorValue,
    );
    await doc.set(team.toMap());
    return team;
  }

  Future<void> saveTeam(Team team) =>
      _teams.doc(team.id).set(team.toMap(), SetOptions(merge: true));
}
