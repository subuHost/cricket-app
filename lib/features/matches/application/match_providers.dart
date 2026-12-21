import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';

// Live data for screens. Each listener is shared by every widget that
// watches it and is kept while a screen shows it, so rebuilding a screen
// (for example on every ball) never restarts the Firestore listener.

final matchProvider = StreamProvider.autoDispose.family<CricketMatch?, String>(
  (ref, id) => ref.watch(matchRepositoryProvider).match(id),
);

final myMembershipProvider = StreamProvider.autoDispose
    .family<MatchMember?, String>(
      (ref, matchId) =>
          ref.watch(matchRepositoryProvider).myMembership(matchId),
    );

final matchMembersProvider = StreamProvider.autoDispose
    .family<List<MatchMember>, String>(
      (ref, matchId) => ref.watch(matchRepositoryProvider).members(matchId),
    );

final liveMatchesProvider = StreamProvider.autoDispose<List<CricketMatch>>(
  (ref) => ref.watch(matchRepositoryProvider).liveMatches(),
);

final myMatchesProvider = StreamProvider.autoDispose<List<CricketMatch>>(
  (ref) => ref.watch(matchRepositoryProvider).myMatches(),
);

/// Every ball of a match, oldest first (for the full commentary).
final matchBallsProvider = StreamProvider.autoDispose
    .family<List<Ball>, String>(
      (ref, matchId) => ref.watch(matchRepositoryProvider).balls(matchId),
    );
