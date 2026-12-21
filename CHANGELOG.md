# Changelog

All notable changes to the app. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow `pubspec.yaml`.

## [Unreleased]

### Added
- Development workflow (`docs/WORKFLOW.md`), roadmap (`docs/ROADMAP.md`),
  `CLAUDE.md`, pull request template and this changelog.
- Roadmap Steps 14 to 26 for the six product modules (Local Cricket Finder,
  verification, registration, commentary, video links, AI summaries) and the
  build order.

## [1.2.0] - not yet released

### Added
- Quick match: type two team names (and optional player names), do the toss
  and start scoring with no saved teams. Quick matches don't count towards
  career stats.
- Links `cricketapp://open/m/<id>` and `cricketapp://open/t/<id>` open a match or
  tournament, also after sign-in.
- Security rules tests on the Firestore emulator, run on GitHub with every push.

### Changed
- Code reorganised into feature folders with Riverpod and go_router; the scoring
  engine is its own package (`packages/cricket_engine`).
- Phone numbers are private: removed from player profiles; captains find a
  player by exact number only.
- Sponsor logos are stored once (`logos/`) instead of inside every match update.
- "My matches" and "Live now" show the newest matches first.
- Every player in the playing XI gets the match counted.

### Fixed
- Undo after starting the 2nd innings early no longer gets stuck.
- Lost database access shows a message instead of crashing.
- Screens no longer restart their live data connection on every ball.
- Only YouTube links can be saved as a match's video link.
- Closed rule gaps: helpers taking over a match, fake tournament results, and
  anyone changing a player's career stats.

## [1.1.0]

### Added
- Edit any ball from the history, local rules (wide and no-ball runs, last man
  standing), retirements, scorecard picture, player of the match and tournament,
  match alerts, tournament web page, sponsor logos, Crashlytics and Analytics.

## [1.0.0]

### Added
- Ball-by-ball scoring with a shared match code, teams, players, tournaments with
  points table, career stats, YouTube streaming with a live score bar, and the
  web scorecard.
