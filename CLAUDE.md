# Cricket App: guide for Claude

Read this, then `docs/ROADMAP.md` (what to build next) and `docs/WORKFLOW.md`
(branches, commits, PRs). Owner: subu, a developer new to Flutter. Explain
Flutter-specific steps plainly.

## Stack
- Flutter (3.50+, Dart 3.14) Android app plus a web scorecard in `hosting/`
  (plain JS modules reading Firestore).
- Firebase project `local-cricket-8713d` (Firestore asia-south1, Auth with
  Google, Hosting, Crashlytics, Analytics, Messaging). Currently on the free
  **Spark** plan: no Cloud Functions deploys and no Storage until Blaze.
- One database for dev and prod until launch (owner's decision).
- State: Riverpod (`flutter_riverpod` 3). Navigation: `go_router`.
- UI import: `package:material_ui/material_ui.dart` (not `flutter/material.dart`).

## Layout
```
lib/app/            shell, router (links cricketapp://open/m/<id>, /t/<id>), config
lib/core/           providers.dart (repositories), models.dart (barrel),
                    data/ (firestore helpers, LogoRepository), widgets/, l10n/strings.dart
lib/features/<f>/   domain/ (data classes), data/ (repositories), application/
                    (stream providers), presentation/ (screens)
packages/cricket_engine/   pure Dart scoring engine (no Flutter, no Firebase)
hosting/            web scorecard, tournament page, OBS overlay
functions/          Cloud Functions (deploy needs Blaze)
tools/rules-test/   security rules tests (node:test on the Firestore emulator)
```

## Commands
```
flutter pub get
flutter analyze                       # must be clean
flutter test                          # app tests (test/)
(cd packages/cricket_engine && dart test)
(cd tools/rules-test && npm install && npm test)   # needs Java 25 for firebase-tools 16
firebase deploy --only firestore,hosting
```

## Conventions
- Screens get repositories with `context.read(xRepositoryProvider)` in callbacks
  and live data with `ref.watch(someStreamProvider(id))` via `AsyncView` or
  `Consumer`. Never create a Firestore stream inside `build` (it restarts every
  rebuild); add a provider in `features/<f>/application/`.
- Scoring logic belongs in `packages/cricket_engine` with unit tests. The app's
  `MatchScoring` (`features/matches/domain/match_scoring.dart`) only connects a
  `CricketMatch` to the engine.
- Every user-facing string goes through `tr('English')` with a Hindi entry in
  `lib/core/l10n/strings.dart`.
- Keep the match document small: it is rewritten every ball and read by every
  viewer. Big or rarely changing data goes in its own document (logos live in
  `logos/{id}`, matches keep only `sponsorLogoId`).
- Phone numbers are private: only `users/{uid}` and the `phoneIndex/{10 digits}`
  lookup. Never add `phone` to `players`.
- Quick matches (`quick: true`) use made-up team and player ids
  (`q_<matchId>_a1`) with no player documents, so they never touch career stats.
- Any change to `firestore.rules` needs tests in `tools/rules-test/rules.test.js`.
  In rules, build document paths literally
  (`/databases/$(database)/documents/matches/$(id)`); a helper that joins a
  string with `/` turns it into one escaped segment and silently fails.
- New Firestore queries with `where` plus `orderBy` need an entry in
  `firestore.indexes.json`. Every list query has a `limit`.
- Data changes must stay compatible with app versions already installed (see
  `docs/WORKFLOW.md` section 6).

## Git
- Work on a branch named in `docs/ROADMAP.md`; never push to `main`.
- Conventional Commit messages; PR title in the same format; squash merge by
  the owner.
- In the PR, update `CHANGELOG.md` (Unreleased) and the step's row in
  `docs/ROADMAP.md`.
