import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/core/data/logo_repository.dart';
import 'package:cricket_app/core/location/location_service.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/finder/data/post_repository.dart';
import 'package:cricket_app/features/matches/data/match_repository.dart';
import 'package:cricket_app/features/players/data/player_repository.dart';
import 'package:cricket_app/features/teams/data/team_repository.dart';
import 'package:cricket_app/features/tournaments/data/tournament_repository.dart';

/// Dependency injection: every repository is created here once and shared.
/// Tests override these providers with fakes.
final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService.instance,
);

String? Function() _uid(Ref ref) {
  final auth = ref.watch(authServiceProvider);
  return () => auth.uid;
}

final logoRepositoryProvider = Provider<LogoRepository>(
  (ref) => LogoRepository(ref.watch(firestoreProvider), _uid(ref)),
);

final playerRepositoryProvider = Provider<PlayerRepository>(
  (ref) => PlayerRepository(ref.watch(firestoreProvider), _uid(ref)),
);

final teamRepositoryProvider = Provider<TeamRepository>(
  (ref) => TeamRepository(ref.watch(firestoreProvider), _uid(ref)),
);

final matchRepositoryProvider = Provider<MatchRepository>(
  (ref) => MatchRepository(ref.watch(firestoreProvider), _uid(ref)),
);

final tournamentRepositoryProvider = Provider<TournamentRepository>(
  (ref) => TournamentRepository(
    ref.watch(firestoreProvider),
    _uid(ref),
    ref.watch(teamRepositoryProvider),
    ref.watch(matchRepositoryProvider),
  ),
);

/// Reads a provider from widget code that has a [BuildContext] but no `ref`
/// (dialogs, helper functions, older screens). New screens should use
/// `ConsumerWidget` and `ref.watch` instead.
extension ReadProvider on BuildContext {
  T read<T>(ProviderListenable<T> provider) =>
      ProviderScope.containerOf(this, listen: false).read(provider);
}

/// Approximate phone location for the cricket finder (Step 14).
final locationServiceProvider = Provider<LocationService>(
  (ref) => const LocationService(),
);

/// Finder posts and replies (Step 15).
final postRepositoryProvider = Provider<PostRepository>(
  (ref) => PostRepository(ref.watch(firestoreProvider), _uid(ref)),
);
