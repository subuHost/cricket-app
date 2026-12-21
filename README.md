# Cricket App

> Contributing: see [docs/WORKFLOW.md](docs/WORKFLOW.md) (branches, commits, pull requests),
> [docs/ROADMAP.md](docs/ROADMAP.md) (what's next) and [CHANGELOG.md](CHANGELOG.md).

A local cricket app for Maharashtra: ball-by-ball scoring, tournaments, player stats, a public live scorecard, and YouTube live streaming with a live score bar. English and Hindi.

**First time? Follow [SETUP.md](SETUP.md)** to connect your own Firebase project and YouTube.

## Version 1 features

| Area | What it does |
| --- | --- |
| Sign-in and profiles | Google sign-in, player profile (role, batting and bowling style, city), English or Hindi |
| Teams | Create teams, add players by name or phone, captain / vice-captain / keeper |
| Match setup | Pick two teams, overs, players per side, ground, toss, playing XI |
| Ball-by-ball scoring | Runs, wides, no-balls, byes, leg byes, all wicket types, undo, swap strike, change bowler, works offline |
| Match code | 6-digit code per match. Other phones join as Scorer, Camera or Viewer; the organiser approves scorer and camera; one phone scores at a time with "Take over scoring" |
| Live scorecard | In the app and on a public web page that opens from a WhatsApp link without installing anything |
| YouTube streaming | Camera phone streams to the organiser's YouTube channel with a live score bar fed from the scorer's phone. Create the YouTube event automatically or paste a stream key. OBS overlay page for desktop streaming |
| Tournaments | Teams, round-robin fixtures, points table with net run rate, most runs and wickets |
| Player stats | Career batting and bowling, updated when each match finishes |
| Money | AdMob banner on viewer screens, tournament sponsor banner on scorecards and the stream |

### Added in version 1.1

- **Fix any ball:** the history button on the scoring screen lists every
  ball. Change runs, extras, the wicket, or the wrong batter or bowler
  (optionally for the whole over), or delete a ball.
- **Local rules** on the Start match screen: runs for a wide or no-ball
  (0, 1 or 2), whether they are bowled again, and last man standing.
- **Retire** button: retired hurt (not a wicket, can bat again) or retired
  out. **Substitute fielder** in catches, stumpings and run outs.
- **Scorecard picture** to share on WhatsApp (share button > Share
  scorecard picture).
- **Player of the match** from MVP points, and **player of the tournament**,
  best batter and best bowler on the tournament leaderboard.
- **Alerts** (bell button) for match start, wickets, innings break and the
  result, for a match or a whole tournament.
- **Tournament web page** (`tournament.html?t=<id>`) with fixtures, points
  table and top players, shared from the tournament screen.
- **Sponsor logo** on the score bar, scorecards, picture and website.
- **Crashlytics** crash reports and basic **Analytics** events.

### Added in version 1.2

- **Quick match:** New match > Quick match. Type two team names (and player
  names if you like), do the toss and start scoring. No saved teams needed;
  quick matches don't count towards career stats.
- Phone numbers are private (exact-number search only), and sponsor logos are
  stored once instead of inside every match update.

## How it works

- **Flutter** Android app, **Firebase** (Authentication + Firestore) on the free Spark plan, **Firebase Hosting** for the web scorecard.
- Every ball is a Firestore document `matches/{id}/balls/{seq}`. The id is the ball's running number and security rules let only the phone that is currently scoring write balls, so two phones can never double-count a ball.
- The scorer phone replays all balls through the scoring engine (`packages/cricket_engine`, unit tested) and writes a small `live` summary and full `scorecard` onto the match document. Viewers, the camera phone and the web page only read that one document: about one read per ball per viewer.
- The camera phone draws the score bar as an image and composites it onto the video with [haishin_kit](https://pub.dev/packages/haishin_kit), then streams over RTMP.

## Project layout

```
lib/
  main.dart                    Start-up (Firebase, crash reports, ads)
  app/                         App shell, router (links), config you fill in
  core/                        Shared code: providers, models barrel, widgets, Hindi strings
  features/<name>/
    domain/                    Data classes (Player, Team, CricketMatch, Tournament)
    data/                      Firestore repositories and services
    presentation/              Screens
packages/cricket_engine/       Pure Dart scoring engine, points table, fixtures, awards (with tests)
hosting/                       Public web scorecard, tournament page and OBS overlay
functions/                     Cloud Functions (match alerts)
firestore.rules                Security rules
test/                          App tests
.github/workflows/ci.yml       Checks run on GitHub for every push
```

Features: `auth`, `players`, `teams`, `matches`, `tournaments`, `streaming`, `notifications`.
Screens get data through Riverpod providers in `lib/core/providers.dart`, for example
`context.read(matchRepositoryProvider)`. Links like `cricketapp://open/m/<matchId>` and
`cricketapp://open/t/<tournamentId>` open a match or tournament in the app.

## Commands

```
flutter test          # run the app tests
(cd packages/cricket_engine && dart test)   # run the scoring engine tests
(cd tools/rules-test && npm install && npm test)   # test security rules (needs Java 25)
flutter analyze       # check the code
flutter run           # run on a connected phone
firebase deploy --only firestore,hosting
```
