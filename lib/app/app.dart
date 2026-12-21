import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'package:cricket_app/app/router.dart';

import 'package:cricket_app/core/l10n/strings.dart';
import 'package:cricket_app/features/auth/data/auth_service.dart';
import 'package:cricket_app/features/finder/presentation/finder_page.dart';
import 'package:cricket_app/features/matches/presentation/matches_page.dart';
import 'package:cricket_app/features/players/presentation/profile_page.dart';
import 'package:cricket_app/features/teams/presentation/teams_page.dart';
import 'package:cricket_app/features/tournaments/presentation/tournaments_page.dart';

class CricketApp extends StatefulWidget {
  const CricketApp({super.key});

  @override
  State<CricketApp> createState() => _CricketAppState();
}

class _CricketAppState extends State<CricketApp> {
  late final GoRouter _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: appLanguage,
      builder: (context, _, _) => MaterialApp.router(
        title: 'Cricket App',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorSchemeSeed: const Color(0xFF1E6F3E),
          useMaterial3: true,
        ),
        routerConfig: _router,
      ),
    );
  }
}

/// Shows sign-in, then profile setup, then the main app.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        if (auth.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (auth.firebaseUser == null) return const SignInPage();
        if (auth.error != null) return _LoadError(error: auth.error!);
        final profile = auth.profile;
        if (profile == null) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (appLanguage.value != profile.language) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => appLanguage.value = profile.language,
          );
        }
        if (!profile.isComplete) return const ProfileEditPage(firstTime: true);
        return const HomePage();
      },
    );
  }
}

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  bool _busy = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.instance.signInWithGoogle();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(Icons.sports_cricket, size: 96, color: scheme.primary),
              const SizedBox(height: 24),
              Text(
                'Cricket App',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                tr('Score local cricket, run tournaments and stream live.'),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 40),
              FilledButton.icon(
                onPressed: _busy ? null : _signIn,
                icon: const Icon(Icons.login),
                label: Text(tr('Sign in with Google')),
              ),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                segments: [
                  for (final e in languages.entries)
                    ButtonSegment(value: e.key, label: Text(e.value)),
                ],
                selected: {appLanguage.value},
                onSelectionChanged: (s) => appLanguage.value = s.first,
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(_error!, style: TextStyle(color: scheme.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;
  StreamSubscription<RemoteMessage>? _openedSub;

  @override
  void initState() {
    super.initState();
    // Tapping a match alert opens that match.
    FirebaseMessaging.instance.getInitialMessage().then(_openAlert).ignore();
    _openedSub = FirebaseMessaging.onMessageOpenedApp.listen(_openAlert);
    // A link opened before sign-in.
    pendingLink.addListener(_openPendingLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPendingLink());
  }

  void _openPendingLink() {
    final link = pendingLink.value;
    if (link == null || !mounted) return;
    pendingLink.value = null;
    context.push(link);
  }

  @override
  void dispose() {
    pendingLink.removeListener(_openPendingLink);
    _openedSub?.cancel();
    super.dispose();
  }

  void _openAlert(RemoteMessage? message) {
    final id = message?.data['matchId'] as String?;
    if (id == null || !mounted) return;
    context.push(AppRoutes.match(id));
  }

  @override
  Widget build(BuildContext context) {
    const pages = [
      MatchesPage(),
      TournamentsPage(),
      FinderPage(),
      TeamsPage(),
      ProfilePage(),
    ];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.sports_cricket),
            label: tr('Matches'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.emoji_events),
            label: tr('Tournaments'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_search),
            label: tr('Find'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups),
            label: tr('Teams'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person),
            label: tr('Profile'),
          ),
        ],
      ),
    );
  }
}

/// Shown when the profile cannot be loaded, instead of spinning forever.
class _LoadError extends StatelessWidget {
  const _LoadError({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    final denied = error.contains('permission-denied');
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 12),
              Text(
                denied
                    ? 'The database refused access. Deploy the security rules '
                          '(firebase deploy --only firestore:rules) and try again.'
                    : 'Could not load your profile. Check the internet connection.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                error,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: AuthService.instance.retry,
                child: Text(tr('Retry')),
              ),
              TextButton(
                onPressed: AuthService.instance.signOut,
                child: Text(tr('Sign out')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
