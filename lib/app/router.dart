import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import 'package:cricket_app/app/app.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/finder/presentation/post_page.dart';
import 'package:cricket_app/features/matches/presentation/match_page.dart';
import 'package:cricket_app/features/tournaments/presentation/tournaments_page.dart';

/// Paths that can be opened from a link, a notification or another screen.
abstract final class AppRoutes {
  static const home = '/';
  static String match(String id) => '/m/$id';
  static String tournament(String id) => '/t/$id';
  static String post(String id) => '/p/$id';
}

/// A link that arrived before the person was signed in. The home screen
/// opens it on top of itself, so Back returns to the app, not out of it.
final pendingLink = ValueNotifier<String?>(null);

/// Builds the app's router.
///
/// Links such as `cricketapp://open/m/<matchId>` open a match directly
/// (`/t/<id>` a tournament, `/p/<id>` a finder post). If the
/// person is not signed in yet, the link is kept and opened after sign-in.
GoRouter buildRouter({AuthService? auth}) {
  final authService = auth ?? AuthService.instance;

  bool ready() {
    final profile = authService.profile;
    return !authService.loading &&
        authService.firebaseUser != null &&
        authService.error == null &&
        profile != null &&
        profile.isComplete;
  }

  return GoRouter(
    refreshListenable: authService,
    redirect: (context, state) {
      final location = state.uri.toString();
      final atHome = state.matchedLocation == AppRoutes.home;
      if (!ready() && !atHome) {
        pendingLink.value = location;
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const AuthGate(),
      ),
      GoRoute(
        path: '/m/:id',
        builder: (context, state) =>
            MatchPage(matchId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/t/:id',
        builder: (context, state) =>
            TournamentPage(tournamentId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/p/:id',
        builder: (context, state) =>
            PostPage(postId: state.pathParameters['id']!),
      ),
    ],
    errorBuilder: (context, state) => const AuthGate(),
  );
}
