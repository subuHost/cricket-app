import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/data/match_repository.dart';
import 'package:cricket_app/features/matches/domain/match.dart';
import 'package:cricket_app/features/teams/data/team_repository.dart';
import 'package:cricket_app/features/tournaments/domain/tournament.dart';

/// Reads and writes tournaments, fixtures and their matches.
///
/// Screens get it from `tournamentRepositoryProvider`; tests can pass a
/// fake that `implements TournamentRepository`.
class TournamentRepository {
  TournamentRepository(
    this._db,
    this._currentUid,
    this._teamRepo,
    this._matchRepo,
  );

  final FirebaseFirestore _db;
  final String? Function() _currentUid;
  final TeamRepository _teamRepo;
  final MatchRepository _matchRepo;

  String get _uid => _currentUid()!;
  CollectionReference<Map<String, dynamic>> get _tournaments =>
      _db.collection('tournaments');
  CollectionReference<Map<String, dynamic>> get _matches =>
      _db.collection('matches');

  Stream<List<Tournament>> tournaments() => _tournaments
      .orderBy('startDate', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(Tournament.fromDoc).toList());

  Stream<Tournament?> tournament(String id) => _tournaments
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Tournament.fromDoc(d) : null);

  Future<Tournament> createTournament(Tournament t) async {
    final doc = _tournaments.doc();
    final created = Tournament(
      id: doc.id,
      name: t.name,
      city: t.city,
      ownerId: _uid,
      overs: t.overs,
      playersPerSide: t.playersPerSide,
      startDate: t.startDate ?? DateTime.now(),
      sponsorName: t.sponsorName,
      sponsorText: t.sponsorText,
      sponsorLogoId: t.sponsorLogoId,
    );
    await doc.set(created.toMap());
    return created;
  }

  /// Saves the tournament and copies its sponsor onto matches not yet
  /// finished, so score bars and scorecards show the new sponsor.
  Future<void> saveTournament(Tournament t) async {
    await _tournaments.doc(t.id).set(t.toMap(), SetOptions(merge: true));
    final all = await _matches.where('tournamentId', isEqualTo: t.id).get();
    final batch = _db.batch();
    for (final d in all.docs) {
      final status = d.data()['status'];
      if (status != 'scheduled' && status != 'live') continue;
      if (d.data()['ownerId'] != _uid) continue;
      batch.update(d.reference, {
        'sponsorName': t.sponsorName,
        'sponsorText': t.sponsorText,
        'sponsorLogoId': t.sponsorLogoId,
      });
    }
    await batch.commit();
  }

  Stream<List<CricketMatch>> tournamentMatches(String tournamentId) => _matches
      .where('tournamentId', isEqualTo: tournamentId)
      .limit(500)
      .snapshots()
      .map(
        (s) => s.docs.map(CricketMatch.fromDoc).toList()
          ..sort((a, b) {
            final r = (a.round ?? 0).compareTo(b.round ?? 0);
            if (r != 0) return r;
            return (a.scheduledAt ?? DateTime(0)).compareTo(
              b.scheduledAt ?? DateTime(0),
            );
          }),
      );

  /// Creates every round-robin match between the tournament's teams.
  Future<int> generateRoundRobin(Tournament t) async {
    final teams = await _teamRepo.teamsByIds(t.teamIds);
    final byId = {for (final team in teams) team.id: team};
    final fixtures = roundRobin(t.teamIds.where(byId.containsKey).toList());
    final batch = _db.batch();
    for (final f in fixtures) {
      final doc = _matches.doc();
      final m = CricketMatch(
        id: doc.id,
        code: await _matchRepo.newMatchCode(),
        ownerId: _uid,
        teamA: TeamRef.of(byId[f.teamAId]!),
        teamB: TeamRef.of(byId[f.teamBId]!),
        tournamentId: t.id,
        round: f.round,
        overs: t.overs,
        playersPerSide: t.playersPerSide,
        sponsorName: t.sponsorName,
        sponsorText: t.sponsorText,
        sponsorLogoId: t.sponsorLogoId,
      );
      batch.set(doc, {...m.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
    return fixtures.length;
  }
}
