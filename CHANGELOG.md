# Changelog

All notable changes to the app. Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow `pubspec.yaml`.

## [Unreleased]

### Added
- Video highlights: every ball is linked to its moment in the match's
  YouTube video. The camera phone saves when the stream started; the
  Commentary screen shows a ▶ time on each ball and a new "Highlights" filter
  (fours, sixes, wickets, milestones). The web scorecard has a "Video
  highlights" card (fours, sixes and wickets, loaded only when asked) and ▶
  links on the latest commentary. The organiser, scorer or camera phone can
  set or nudge the start time under "Video sync" (for a stream from another
  app, or to fix the timing).

- Tournament groups and knockouts: the organiser creates fixtures as one
  league or as groups (drawn at random or in the order teams were added) and
  picks how many teams go through. Each group has its own points table with
  the qualifying places marked. A new Knockouts tab seeds the bracket from the
  tables (group winners first, byes for top seeds when needed), and the next
  round's matches are created once both teams are known. The web tournament
  page shows the group tables and the bracket.
- Teams from other people can ask to play in a tournament from its Teams tab;
  the organiser approves or rejects each request.
- Auto commentary: every ball gets a commentary line in English and Hindi,
  written by the scoring engine (runs, boundaries, extras, wickets with the
  fielder and the batter's score, end of over, fifties, hundreds, hat-tricks,
  five-wicket hauls, end of innings). The live scorecard shows the newest
  lines; a Commentary screen shows the whole match with a "Key moments"
  filter. The web scorecard shows the last 6 lines with an English/Hindi
  switch. Fixing a ball fixes its commentary too.
- Partnerships: every stand with both batters' runs and balls in the
  scorecard (app and web), and the current partnership on the live card.
- Charts on the match page and the web scorecard: Manhattan (runs and wickets
  in each over), worm (both teams' totals over by over) and wagon wheel (runs
  by part of the ground, per batter in the app).
- Wagon wheel input: after a scoring shot the scorer taps where it went, or
  skips. It can be turned off on the scoring screen for faster scoring.
- Profile and team foundations for the local cricket finder (Step 14):
  players can set their area (picked from a list of Pune areas or from the
  phone's approximate location), skill level, age group and the kinds of
  cricket they play, and choose to appear in player search. Only a 5 km area
  code is saved, never an exact location, and under-18 players can never be
  shown in search (enforced by the security rules). Teams get an area, a
  "looking for players" switch and team admins: the owner can let other
  players with an account manage the squad.
- Availability and posts for the local cricket finder (Step 15): players
  tick when they are usually free in a week (morning, afternoon, evening or
  night on each day), shown on their profile. A new Find tab lists "need
  players" posts (a team admin asks for 1 to 11 players for a match day) and
  "looking for a team" posts (a player says when they are free), soonest
  first. People answer with a reply that only the post's author and the
  team's admins can read; the author accepts or declines with a short
  message such as where to meet. Phone numbers are blocked in posts and
  replies, posts disappear after their day or when closed, and under-18
  players can't post or answer "need players" (enforced by the security
  rules). Deleting an account also deletes its posts and replies.
- Super over: when a match is tied the scorer can play a super over (one over
  and two wickets each, the side that batted second bats first), and another
  one if the super over is tied too. Super overs are shown on the scorecard
  but don't count towards career stats, awards or net run rate.
- Revised target: at the innings break or during the chase the scorer can cut
  the chase's overs (rain, bad light) and set a new target. The app suggests a
  target from its own estimate of overs and wickets left (not official DLS),
  and the scorer can change it. Results say "(revised target)", and NRR uses
  the revised overs for both sides as in the ICC playing conditions.
- Development workflow (`docs/WORKFLOW.md`), roadmap (`docs/ROADMAP.md`),
  `CLAUDE.md`, pull request template and this changelog.
- Roadmap Steps 14 to 26 for the six product modules (Local Cricket Finder,
  verification, registration, commentary, video links, AI summaries) and the
  build order.

### Fixed
- Fixing a ball no longer drops the time it was first recorded.
- Match page: restored the PDF export import lost in a merge on `main`.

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
