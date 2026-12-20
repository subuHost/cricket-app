import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';
import '../scoring/ball.dart';
import '../scoring/engine.dart';
import '../scoring/fixtures.dart';
import '../scoring/snapshot.dart';
import 'analytics.dart';
import 'auth_service.dart';

/// All Firestore reads and writes live here, so screens stay simple.
class Repository {
  Repository._();

  static final instance = Repository._();

  final _db = FirebaseFirestore.instance;
  final _random = Random.secure();

  String get _uid => AuthService.instance.uid!;

  CollectionReference<Map<String, dynamic>> get _players =>
      _db.collection('players');
  CollectionReference<Map<String, dynamic>> get _teams =>
      _db.collection('teams');
  CollectionReference<Map<String, dynamic>> get _tournaments =>
      _db.collection('tournaments');
  CollectionReference<Map<String, dynamic>> get _matches =>
      _db.collection('matches');

  // -------------------------------------------------------------------------
  // Players
  // -------------------------------------------------------------------------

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

  // -------------------------------------------------------------------------
  // Teams
  // -------------------------------------------------------------------------

  Stream<List<Team>> myTeams() => _teams
      .where('ownerId', isEqualTo: _uid)
      .snapshots()
      .map((s) => s.docs.map(Team.fromDoc).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Stream<Team?> team(String id) =>
      _teams.doc(id).snapshots().map((d) => d.exists ? Team.fromDoc(d) : null);

  Future<List<Team>> teamsByIds(List<String> ids) async {
    final result = <Team>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.sublist(i, min(i + 30, ids.length));
      final snap = await _teams.where(FieldPath.documentId, whereIn: chunk).get();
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

  // -------------------------------------------------------------------------
  // Tournaments
  // -------------------------------------------------------------------------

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
      sponsorLogo: t.sponsorLogo,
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
        'sponsorLogo': t.sponsorLogo,
      });
    }
    await batch.commit();
  }

  Stream<List<CricketMatch>> tournamentMatches(String tournamentId) => _matches
      .where('tournamentId', isEqualTo: tournamentId)
      .snapshots()
      .map((s) => s.docs.map(CricketMatch.fromDoc).toList()
        ..sort((a, b) {
          final r = (a.round ?? 0).compareTo(b.round ?? 0);
          if (r != 0) return r;
          return (a.scheduledAt ?? DateTime(0)).compareTo(
            b.scheduledAt ?? DateTime(0),
          );
        }));

  /// Creates every round-robin match between the tournament's teams.
  Future<int> generateRoundRobin(Tournament t) async {
    final teams = await teamsByIds(t.teamIds);
    final byId = {for (final team in teams) team.id: team};
    final fixtures = roundRobin(t.teamIds.where(byId.containsKey).toList());
    final batch = _db.batch();
    for (final f in fixtures) {
      final doc = _matches.doc();
      final m = CricketMatch(
        id: doc.id,
        code: await _uniqueCode(),
        ownerId: _uid,
        teamA: TeamRef.of(byId[f.teamAId]!),
        teamB: TeamRef.of(byId[f.teamBId]!),
        tournamentId: t.id,
        round: f.round,
        overs: t.overs,
        playersPerSide: t.playersPerSide,
        sponsorName: t.sponsorName,
        sponsorText: t.sponsorText,
        sponsorLogo: t.sponsorLogo,
      );
      batch.set(doc, {...m.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    }
    await batch.commit();
    return fixtures.length;
  }

  // -------------------------------------------------------------------------
  // Matches
  // -------------------------------------------------------------------------

  Stream<CricketMatch?> match(String id) => _matches
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? CricketMatch.fromDoc(d) : null);

  Stream<List<CricketMatch>> liveMatches() => _matches
      .where('status', isEqualTo: MatchStatus.live.name)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(CricketMatch.fromDoc).toList());

  Stream<List<CricketMatch>> myMatches() => _matches
      .where('ownerId', isEqualTo: _uid)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(CricketMatch.fromDoc).toList()
        ..sort((a, b) => (b.scheduledAt ?? DateTime(0)).compareTo(
          a.scheduledAt ?? DateTime(0),
        )));

  Future<CricketMatch> createMatch({
    required Team teamA,
    required Team teamB,
    required int overs,
    required int playersPerSide,
    required String ground,
    Tournament? tournament,
  }) async {
    final doc = _matches.doc();
    final m = CricketMatch(
      id: doc.id,
      code: await _uniqueCode(),
      ownerId: _uid,
      teamA: TeamRef.of(teamA),
      teamB: TeamRef.of(teamB),
      tournamentId: tournament?.id,
      overs: overs,
      playersPerSide: playersPerSide,
      ground: ground,
      scheduledAt: DateTime.now(),
      sponsorName: tournament?.sponsorName ?? '',
      sponsorText: tournament?.sponsorText ?? '',
      sponsorLogo: tournament?.sponsorLogo ?? '',
    );
    await doc.set({...m.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    Analytics.log('match_created', {'tournament': tournament == null ? 0 : 1});
    return m;
  }

  /// A 6-digit code not used by any match that is still running.
  Future<String> _uniqueCode() async {
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = (100000 + _random.nextInt(900000)).toString();
      final existing = await _matches.where('code', isEqualTo: code).get();
      final inUse = existing.docs.any((d) {
        final status = d.data()['status'];
        return status == 'scheduled' || status == 'live';
      });
      if (!inUse) return code;
    }
    throw StateError('Could not create a match code. Please try again.');
  }

  Future<CricketMatch?> findByCode(String code) async {
    final snap = await _matches.where('code', isEqualTo: code.trim()).get();
    final open = snap.docs.map(CricketMatch.fromDoc).where(
      (m) => m.status == MatchStatus.scheduled || m.status == MatchStatus.live,
    );
    return open.isEmpty ? null : open.first;
  }

  /// Saves toss, playing XIs and starts the match with the owner as scorer.
  Future<void> startMatch(
    CricketMatch m, {
    required String tossWinnerId,
    required String tossDecision,
    required List<Player> xiA,
    required List<Player> xiB,
    MatchRules rules = const MatchRules(),
    String? scorerUid,
  }) async {
    final battingFirst = tossDecision == 'bat'
        ? tossWinnerId
        : (tossWinnerId == m.teamA.id ? m.teamB.id : m.teamA.id);
    await _matches.doc(m.id).update({
      'tossWinnerId': tossWinnerId,
      'tossDecision': tossDecision,
      'battingFirstTeamId': battingFirst,
      'xiA': xiA.map((p) => p.id).toList(),
      'xiB': xiB.map((p) => p.id).toList(),
      'playerNames': {for (final p in [...xiA, ...xiB]) p.id: p.name},
      'playersPerSide': max(2, min(xiA.length, xiB.length)),
      'status': MatchStatus.live.name,
      'activeScorerUid': scorerUid ?? _uid,
      'scheduledAt': Timestamp.now(),
      'rules': rules.toMap(),
    });
    Analytics.log('match_started', {
      'overs': m.overs,
      'local_rules': rules.isStandard ? 0 : 1,
    });
  }

  Future<void> updateMatchFields(String matchId, Map<String, dynamic> data) =>
      _matches.doc(matchId).update(data);

  // Members (match code joins) ----------------------------------------------

  Stream<List<MatchMember>> members(String matchId) => _matches
      .doc(matchId)
      .collection('members')
      .snapshots()
      .map((s) => s.docs.map(MatchMember.fromDoc).toList());

  Stream<MatchMember?> myMembership(String matchId) => _matches
      .doc(matchId)
      .collection('members')
      .doc(_uid)
      .snapshots()
      .map((d) => d.exists ? MatchMember.fromDoc(d) : null);

  Future<void> requestJoin(String matchId, MemberRole role) {
    final name = AuthService.instance.profile?.name ?? 'Someone';
    return _matches.doc(matchId).collection('members').doc(_uid).set({
      'name': name,
      'role': role.name,
      // Viewers join straight away; scorer and camera need approval.
      'approved': role == MemberRole.viewer,
      'requestedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setMemberApproved(String matchId, String uid, bool approved) {
    final ref = _matches.doc(matchId).collection('members').doc(uid);
    return approved ? ref.update({'approved': true}) : ref.delete();
  }

  /// Makes this phone the one that scores. The previous scorer's screen locks.
  Future<void> takeOverScoring(String matchId) =>
      _matches.doc(matchId).update({'activeScorerUid': _uid});

  // Balls ---------------------------------------------------------------------

  Stream<List<Ball>> balls(String matchId) => _matches
      .doc(matchId)
      .collection('balls')
      .snapshots()
      .map((s) => s.docs.map((d) => Ball.fromMap(d.data())).toList()
        ..sort((a, b) => a.seq.compareTo(b.seq)));

  /// Records one ball and refreshes the live score on the match document.
  ///
  /// The ball id is its running number. Security rules only allow creating a
  /// ball id once, so a second phone sending the same ball is rejected.
  Future<void> recordBall(
    CricketMatch m,
    Ball ball,
    MatchSnapshot snapshot,
  ) async {
    final batch = _db.batch();
    final ref = _matches.doc(m.id).collection('balls').doc(ball.docId);
    batch.set(ref, {...ball.toMap(), 'at': FieldValue.serverTimestamp()});
    batch.update(_matches.doc(m.id), _snapshotFields(snapshot));
    await batch.commit();
  }

  /// Replaces balls already recorded (the scorer fixed a mistake).
  Future<void> editBalls(
    CricketMatch m,
    List<Ball> balls,
    MatchSnapshot snapshot,
  ) async {
    final batch = _db.batch();
    for (final ball in balls) {
      batch.set(_matches.doc(m.id).collection('balls').doc(ball.docId), {
        ...ball.toMap(),
        'editedAt': FieldValue.serverTimestamp(),
        'editedBy': _uid,
      });
    }
    batch.update(_matches.doc(m.id), _snapshotFields(snapshot));
    await batch.commit();
  }

  /// Removes any ball (the last one for undo, or one from the history).
  Future<void> undoBall(
    CricketMatch m,
    Ball ball,
    MatchSnapshot snapshot,
  ) async {
    final batch = _db.batch();
    batch.delete(_matches.doc(m.id).collection('balls').doc(ball.docId));
    batch.update(_matches.doc(m.id), _snapshotFields(snapshot));
    await batch.commit();
  }

  Future<void> refreshSnapshot(String matchId, MatchSnapshot snapshot) =>
      _matches.doc(matchId).update(_snapshotFields(snapshot));

  Map<String, dynamic> _snapshotFields(MatchSnapshot s) => {
    'live': s.buildLive(),
    'scorecard': s.buildScorecard(),
    'secondInningsStarted': s.state.innings.length > 1,
  };

  /// Finishes the match: saves the result and adds every player's figures to
  /// their career stats. Runs once (guarded by `statsApplied`).
  Future<void> completeMatch(CricketMatch m, MatchSnapshot s) async {
    final playerStats = s.buildPlayerStats();
    final result = s.state.result;
    await _db.runTransaction((tx) async {
      final matchRef = _matches.doc(m.id);
      final fresh = await tx.get(matchRef);
      if (fresh.data()?['statsApplied'] == true) return;

      final playerRefs = {
        for (final id in playerStats.keys) id: _players.doc(id),
      };
      final playerDocs = <String, DocumentSnapshot<Map<String, dynamic>>>{};
      for (final e in playerRefs.entries) {
        playerDocs[e.key] = await tx.get(e.value);
      }

      for (final e in playerStats.entries) {
        final doc = playerDocs[e.key]!;
        if (!doc.exists) continue;
        final current = PlayerStats.fromMap(
          Map<String, dynamic>.from(doc.data()?['stats'] as Map? ?? {}),
        );
        final p = e.value;
        final runs = p['runs'] as int;
        final wickets = p['wickets'] as int;
        final runsConceded = p['runsConceded'] as int;
        final batted = p['batted'] as bool;
        final bowled = (p['ballsBowled'] as int) > 0;
        final betterBowling =
            bowled &&
            (wickets > current.bestWickets ||
                (wickets == current.bestWickets &&
                    (current.bestWickets == 0 && current.bestRuns == 0 ||
                        runsConceded < current.bestRuns)));
        tx.set(playerRefs[e.key]!, {
          'stats': {
            'matches': FieldValue.increment(1),
            'innings': FieldValue.increment(batted ? 1 : 0),
            'notOuts': FieldValue.increment(batted && p['out'] != true ? 1 : 0),
            'runs': FieldValue.increment(runs),
            'balls': FieldValue.increment(p['balls'] as int),
            'fours': FieldValue.increment(p['fours'] as int),
            'sixes': FieldValue.increment(p['sixes'] as int),
            'fifties': FieldValue.increment(runs >= 50 && runs < 100 ? 1 : 0),
            'hundreds': FieldValue.increment(runs >= 100 ? 1 : 0),
            'highest': max(current.highest, runs),
            'ballsBowled': FieldValue.increment(p['ballsBowled'] as int),
            'runsConceded': FieldValue.increment(runsConceded),
            'wickets': FieldValue.increment(wickets),
            if (betterBowling) 'bestWickets': wickets,
            if (betterBowling) 'bestRuns': runsConceded,
          },
        }, SetOptions(merge: true));
      }

      tx.update(matchRef, {
        ..._snapshotFields(s),
        'status': MatchStatus.completed.name,
        'resultText': s.resultText,
        'winnerTeamId': result?.winnerTeamId,
        'isTie': result?.isTie ?? false,
        'inningsSummaries': s
            .buildInningsSummaries()
            .map((e) => e.toMap())
            .toList(),
        'playerMatchStats': playerStats,
        'statsApplied': true,
        'awards': s.buildAwards(),
        'completedAt': FieldValue.serverTimestamp(),
      });
    });
    Analytics.log('match_completed');
  }

  Future<void> abandonMatch(String matchId) => _matches.doc(matchId).update({
    'status': MatchStatus.abandoned.name,
    'resultText': 'No result',
  });

  /// Builds a [MatchState] for a match from its balls.
  static MatchState stateFor(CricketMatch m, List<Ball> balls) =>
      ScoringEngine.replay(
        m.config,
        balls,
        secondInningsStarted: m.secondInningsStarted,
      );

  static MatchSnapshot snapshotFor(CricketMatch m, MatchState state) =>
      MatchSnapshot(
        state: state,
        names: m.playerNames,
        teamNames: {m.teamA.id: m.teamA.name, m.teamB.id: m.teamB.name},
        teamShortNames: {
          m.teamA.id: m.teamA.shortName,
          m.teamB.id: m.teamB.shortName,
        },
      );
}
