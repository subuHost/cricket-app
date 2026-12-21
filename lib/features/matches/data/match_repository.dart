import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cricket_engine/cricket_engine.dart';

import 'package:cricket_app/core/analytics.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/matches/domain/match.dart';
import 'package:cricket_app/features/matches/domain/quick_match.dart';
import 'package:cricket_app/features/players/domain/player.dart';
import 'package:cricket_app/features/teams/domain/team.dart';
import 'package:cricket_app/features/tournaments/domain/tournament.dart';

/// Reads and writes matches, helpers (match code members) and balls.
///
/// Screens get it from `matchRepositoryProvider`; tests can pass a
/// fake that `implements MatchRepository`.
class MatchRepository {
  MatchRepository(this._db, this._currentUid);

  final FirebaseFirestore _db;
  final String? Function() _currentUid;

  String get _uid => _currentUid()!;
  CollectionReference<Map<String, dynamic>> get _players =>
      _db.collection('players');
  CollectionReference<Map<String, dynamic>> get _matches =>
      _db.collection('matches');

  final _random = Random.secure();

  Stream<CricketMatch?> match(String id) => _matches
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? CricketMatch.fromDoc(d) : null);

  Stream<List<CricketMatch>> liveMatches() => _matches
      .where('status', isEqualTo: MatchStatus.live.name)
      .orderBy('scheduledAt', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(CricketMatch.fromDoc).toList());

  /// The newest 50 matches this person organised (needs the
  /// ownerId + scheduledAt index in firestore.indexes.json).
  Stream<List<CricketMatch>> myMatches() => _matches
      .where('ownerId', isEqualTo: _uid)
      .orderBy('scheduledAt', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map(CricketMatch.fromDoc).toList());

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
      code: await newMatchCode(),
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
      sponsorLogoId: tournament?.sponsorLogoId ?? '',
    );
    await doc.set({...m.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    Analytics.log('match_created', {'tournament': tournament == null ? 0 : 1});
    return m;
  }

  /// Creates and starts a quick match: teams and players are typed in, with
  /// no saved teams or player profiles. Returns the new match id.
  Future<String> createQuickMatch({
    required String teamAName,
    required String teamBName,
    required List<String> playersA,
    required List<String> playersB,
    required int overs,
    required bool teamAWonToss,
    required String tossDecision,
    String ground = '',
    MatchRules rules = const MatchRules(),
  }) async {
    final doc = _matches.doc();
    TeamRef team(String side, String name) => TeamRef(
      id: QuickMatch.teamId(doc.id, side),
      name: name,
      shortName: QuickMatch.shortName(name),
    );
    List<Player> squad(String side, List<String> names) => [
      for (var i = 0; i < names.length; i++)
        Player(id: QuickMatch.playerId(doc.id, side, i + 1), name: names[i]),
    ];
    final m = CricketMatch(
      id: doc.id,
      code: await newMatchCode(),
      ownerId: _uid,
      teamA: team('a', teamAName),
      teamB: team('b', teamBName),
      overs: overs,
      playersPerSide: min(playersA.length, playersB.length),
      ground: ground,
      scheduledAt: DateTime.now(),
      isQuick: true,
    );
    await doc.set({...m.toMap(), 'createdAt': FieldValue.serverTimestamp()});
    await startMatch(
      m,
      tossWinnerId: teamAWonToss ? m.teamA.id : m.teamB.id,
      tossDecision: tossDecision,
      xiA: squad('a', playersA),
      xiB: squad('b', playersB),
      rules: rules,
    );
    Analytics.log('quick_match_created', {'overs': overs});
    return doc.id;
  }

  /// A 6-digit code not used by any match that is still running.
  Future<String> newMatchCode() async {
    for (var attempt = 0; attempt < 10; attempt++) {
      final code = (100000 + _random.nextInt(900000)).toString();
      final existing = await _matches
          .where('code', isEqualTo: code)
          .limit(20)
          .get();
      final inUse = existing.docs.any((d) {
        final status = d.data()['status'];
        return status == 'scheduled' || status == 'live';
      });
      if (!inUse) return code;
    }
    throw StateError('Could not create a match code. Please try again.');
  }

  Future<CricketMatch?> findByCode(String code) async {
    final snap = await _matches
        .where('code', isEqualTo: code.trim())
        .limit(20)
        .get();
    final open = snap.docs
        .map(CricketMatch.fromDoc)
        .where(
          (m) =>
              m.status == MatchStatus.scheduled || m.status == MatchStatus.live,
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
      // Lets future screens find "matches of this player" with one query.
      'playerIds': [...xiA, ...xiB].map((p) => p.id).toList(),
      'playerNames': {
        for (final p in [...xiA, ...xiB]) p.id: p.name,
      },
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

  /// Saves when the match video started (server time now), unless it is
  /// already set. Called by the camera phone when it goes live.
  Future<void> markStreamStarted(String matchId) =>
      _db.runTransaction((tx) async {
        final ref = _matches.doc(matchId);
        final fresh = await tx.get(ref);
        if (fresh.data()?['streamStartAt'] != null) return;
        tx.update(ref, {'streamStartAt': FieldValue.serverTimestamp()});
      });

  /// Sets (or clears, with null) when the match video started.
  Future<void> setStreamStart(String matchId, DateTime? at) => _matches
      .doc(matchId)
      .update({'streamStartAt': at == null ? null : Timestamp.fromDate(at)});

  Future<void> updateMatchFields(String matchId, Map<String, dynamic> data) =>
      _matches.doc(matchId).update(data);

  // Members (match code joins) ----------------------------------------------

  Stream<List<MatchMember>> members(String matchId) => _matches
      .doc(matchId)
      .collection('members')
      .limit(50)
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
      .map(
        (s) =>
            s.docs.map((d) => _ballFrom(d.data())).toList()
              ..sort((a, b) => a.seq.compareTo(b.seq)),
      );

  /// A ball with its saved time (`at`) as a [DateTime] for the engine.
  static Ball _ballFrom(Map<String, dynamic> data) {
    final at = data['at'];
    return Ball.fromMap({...data, 'at': at is Timestamp ? at.toDate() : null});
  }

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

  /// Replaces balls already recorded (the scorer fixed a mistake). Each ball
  /// keeps the time it was first saved, so its video link still works.
  Future<void> editBalls(
    CricketMatch m,
    List<Ball> balls,
    MatchSnapshot snapshot,
  ) async {
    final batch = _db.batch();
    for (final ball in balls) {
      batch.set(_matches.doc(m.id).collection('balls').doc(ball.docId), {
        ...ball.toMap(),
        if (ball.at != null) 'at': Timestamp.fromDate(ball.at!),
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
    'inningsStarted': s.state.innings.length,
  };

  /// Opens the next innings (2nd innings or a super over) before its first
  /// ball, so the scorer can pick openers.
  Future<void> startNextInnings(CricketMatch m, MatchSnapshot next) =>
      _matches.doc(m.id).update(_snapshotFields(next));

  /// Saves (or clears, with nulls) a revised target for the chase.
  Future<void> setRevisedTarget(
    CricketMatch m, {
    required int? overs,
    required int? target,
    required MatchSnapshot snapshot,
  }) => _matches.doc(m.id).update({
    'revisedOvers': overs,
    'revisedTarget': target,
    ..._snapshotFields(snapshot),
  });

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
            // Security rules check this match really is finishing now.
            'lastMatchId': m.id,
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
}
