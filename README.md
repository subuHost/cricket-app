# Cricket App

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

## How it works

- **Flutter** Android app, **Firebase** (Authentication + Firestore) on the free Spark plan, **Firebase Hosting** for the web scorecard.
- Every ball is a Firestore document `matches/{id}/balls/{seq}`. The id is the ball's running number and security rules let a ball be created only once, by the phone that is currently scoring, so two phones can never double-count a ball.
- The scorer phone replays all balls through the scoring engine (`lib/scoring/engine.dart`, unit tested) and writes a small `live` summary and full `scorecard` onto the match document. Viewers, the camera phone and the web page only read that one document: about one read per ball per viewer.
- The camera phone draws the score bar as an image and composites it onto the video with [haishin_kit](https://pub.dev/packages/haishin_kit), then streams over RTMP.

## Project layout

```
lib/
  main.dart                    Start-up (Firebase, ads)
  config.dart                  Values you fill in during setup
  l10n/strings.dart            Hindi translations (tr('English text'))
  models/models.dart           Player, Team, Tournament, Match
  scoring/                     Pure scoring logic (engine, points table, fixtures, snapshot)
  services/                    Sign-in, Firestore repository, YouTube API
  streaming/                   Score bar image and stream settings
  ui/                          Screens
hosting/                       Public web scorecard and OBS overlay
firestore.rules                Security rules
test/engine_test.dart          Scoring engine, points table and fixtures tests
```

## Commands

```
flutter test          # run the tests
flutter analyze       # check the code
flutter run           # run on a connected phone
firebase deploy --only firestore:rules,hosting
```
