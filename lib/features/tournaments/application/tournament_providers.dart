import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cricket_app/core/models.dart';
import 'package:cricket_app/core/providers.dart';

final tournamentMatchesProvider = StreamProvider.autoDispose
    .family<List<CricketMatch>, String>(
      (ref, tournamentId) => ref
          .watch(tournamentRepositoryProvider)
          .tournamentMatches(tournamentId),
    );

final tournamentEntriesProvider = StreamProvider.autoDispose
    .family<List<TournamentEntry>, String>(
      (ref, tournamentId) =>
          ref.watch(tournamentRepositoryProvider).entries(tournamentId),
    );
