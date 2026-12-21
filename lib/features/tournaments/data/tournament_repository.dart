import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/features/matches/data/match_repository.dart';
import 'package:cricket_app/features/matches/domain/match.dart';
import 'package:cricket_app/features/teams/data/team_repository.dart';
import 'package:cricket_app/features/teams/domain/team.dart';
import 'package:cricket_app/features/tournaments/domain/tournament.dart';
import 'package:cricket_app/features/tournaments/domain/tournament_stages.dart';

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

  /// Sets up the first stage and creates its matches: one league of all
  /// teams when [groupCount] is 1, else groups that each play a round robin.
  /// [qualifiers] teams from each group go to the knockouts (0 for none).
  /// With [shuffle] the groups are drawn at random; otherwise teams are dealt
  /// in the order they were added. Returns the number of matches created.
  Future<int> createGroupStage(
    Tournament t, {
    required int groupCount,
    required int qualifiers,
    bool shuffle = false,
  }) async {
    final teams = await _teamRepo.teamsByIds(t.teamIds);
    final byId = {for (final team in teams) team.id: team};
    final ids = t.teamIds.where(byId.containsKey).toList();
    if (shuffle) ids.shuffle();
    final groups = groupCount <= 1 ? <Group>[] : drawGroups(ids, groupCount);
    final fixtures = groups.isEmpty ? roundRobin(ids) : groupFixtures(groups);

    await _tournaments.doc(t.id).update({
      'groups': [for (final g in groups) g.toMap()],
      'qualifiersPerGroup': qualifiers,
      'knockoutSeeds': <String>[],
    });
    await _createMatches(
      t,
      {for (final e in byId.entries) e.key: TeamRef.of(e.value)},
      [
        for (final f in fixtures)
          _NewMatch(f.teamAId, f.teamBId, round: f.round, group: f.group),
      ],
    );
    return fixtures.length;
  }

  /// Saves the knockout [seeds] (best first) and creates the first knockout
  /// matches.
  Future<int> startKnockouts(
    Tournament t,
    List<CricketMatch> matches,
    List<String> seeds,
    int qualifiers,
  ) async {
    await _tournaments.doc(t.id).update({
      'knockoutSeeds': seeds,
      'qualifiersPerGroup': qualifiers,
    });
    final started = Tournament(
      id: t.id,
      name: t.name,
      ownerId: t.ownerId,
      teamIds: t.teamIds,
      groups: t.groups,
      qualifiersPerGroup: qualifiers,
      knockoutSeeds: seeds,
    );
    return createKnockoutMatches(started, matches);
  }

  /// Creates a match for every knockout tie whose two teams are now known.
  Future<int> createKnockoutMatches(
    Tournament t,
    List<CricketMatch> matches,
  ) async {
    final stages = TournamentStages(t, matches);
    final ties = stages.tiesToCreate();
    if (ties.isEmpty) return 0;
    // Team names as the group matches saved them; fetch any others.
    final refs = <String, TeamRef>{
      for (final m in matches) ...{m.teamA.id: m.teamA, m.teamB.id: m.teamB},
    };
    final missing = {
      for (final tie in ties) ...[tie.teamAId!, tie.teamBId!],
    }.where((id) => !refs.containsKey(id)).toList();
    for (final team in await _teamRepo.teamsByIds(missing)) {
      refs[team.id] = TeamRef.of(team);
    }
    for (final id in missing) {
      refs.putIfAbsent(id, () => TeamRef(id: id, name: 'Team', shortName: ''));
    }
    await _createMatches(t, refs, [
      for (final tie in ties)
        _NewMatch(
          tie.teamAId!,
          tie.teamBId!,
          koRound: tie.round,
          koSlot: tie.slot,
        ),
    ]);
    return ties.length;
  }

  /// Writes matches in batches of 400 (Firestore allows 500 per batch).
  Future<void> _createMatches(
    Tournament t,
    Map<String, TeamRef> teams,
    List<_NewMatch> fixtures,
  ) async {
    final codes = await Future.wait([
      for (final _ in fixtures) _matchRepo.newMatchCode(),
    ]);
    for (var start = 0; start < fixtures.length; start += 400) {
      final batch = _db.batch();
      for (var i = start; i < fixtures.length && i < start + 400; i++) {
        final f = fixtures[i];
        final doc = _matches.doc();
        final m = CricketMatch(
          id: doc.id,
          code: codes[i],
          ownerId: _uid,
          teamA: teams[f.teamA]!,
          teamB: teams[f.teamB]!,
          tournamentId: t.id,
          round: f.round,
          group: f.group,
          stage: f.koRound == null ? null : CricketMatch.knockoutStage,
          koRound: f.koRound,
          koSlot: f.koSlot,
          overs: t.overs,
          playersPerSide: t.playersPerSide,
          sponsorName: t.sponsorName,
          sponsorText: t.sponsorText,
          sponsorLogoId: t.sponsorLogoId,
        );
        batch.set(doc, {
          ...m.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
  }

  // ---------------------------------------------------------------------
  // Entries: other people's teams ask to play; the organiser approves.
  // ---------------------------------------------------------------------

  Stream<List<TournamentEntry>> entries(String tournamentId) => _tournaments
      .doc(tournamentId)
      .collection('entries')
      .limit(200)
      .snapshots()
      .map((s) => s.docs.map(TournamentEntry.fromDoc).toList());

  /// The signed-in person asks for their [team] to play in the tournament.
  Future<void> applyToTournament(String tournamentId, Team team) =>
      _tournaments.doc(tournamentId).collection('entries').doc(team.id).set({
        ...TournamentEntry(
          teamId: team.id,
          teamName: team.name,
          shortName: team.shortName,
          ownerId: _uid,
        ).toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// The team owner takes back a request, or the organiser removes it.
  Future<void> deleteEntry(String tournamentId, String teamId) =>
      _tournaments.doc(tournamentId).collection('entries').doc(teamId).delete();

  /// The organiser accepts or turns down a request. Accepting adds the team.
  Future<void> decideEntry(
    Tournament t,
    TournamentEntry entry, {
    required bool approve,
  }) async {
    final batch = _db.batch();
    batch.update(
      _tournaments.doc(t.id).collection('entries').doc(entry.teamId),
      {'status': approve ? TournamentEntry.approved : TournamentEntry.rejected},
    );
    if (approve) {
      batch.update(_tournaments.doc(t.id), {
        'teamIds': FieldValue.arrayUnion([entry.teamId]),
      });
    }
    await batch.commit();
  }
}

class _NewMatch {
  const _NewMatch(
    this.teamA,
    this.teamB, {
    this.round,
    this.group,
    this.koRound,
    this.koSlot,
  });

  final String teamA;
  final String teamB;
  final int? round;
  final String? group;
  final int? koRound;
  final int? koSlot;
}
