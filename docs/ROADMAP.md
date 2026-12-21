# Roadmap

Goal: a local cricket app for Maharashtra (Hindi and English) that grows to
national scale: scoring, live streaming, tournaments, stats, and a better
experience than the big apps. Money comes from ads and sponsor banners.

Design documents (owner's Claude account):
- Architecture plan: https://claude.ai/artifact/2j46QebLmEQGgfkqpGF5w3
- Product spec, gap analysis and competitor comparison: https://claude.ai/artifact/UvrjqHLb4nBEhs82KwwwGW

Each step gets its own thread and branch (see `docs/WORKFLOW.md`). When a step
merges, its PR updates the status here.

## Status

| # | Step | Status | Branch | Needs |
|---|---|---|---|---|
| 1 | Foundation: engine package, feature folders, Riverpod, go_router, CI | Done (1.2) | merged | |
| – | Review fixes: private phones, rules hardening, logos, indexes | Done (1.2) | merged | |
| 2 | Data and security: Cloud Functions own derived data, App Check, dev/prod projects | Waiting | `feat/step-2-server-data` | Blaze plan, dev Firebase project |
| 3 | Quick match with no saved teams | Done (1.2) | merged | |
| 4 | Super over and revised target (reduced overs, D/L-style par) | In review (1.3) | `feat/step-4-super-over` | |
| 5 | Partnerships, wagon wheel, Manhattan and worm charts | In review (1.3) | `feat/step-5-charts` | |
| 6 | Player career page and leaderboards | To do | `feat/step-6-career` | Step 2 for server stats |
| 7 | Tournaments: groups, knockouts, points table and NRR | In review (1.4) | `claude/project-thread-xl5hvw` | |
| 8 | Head-to-head comparison | To do | `feat/step-8-head-to-head` | Step 2 |
| 9 | Export scorecard and tournament PDF | In review | `feat/step-9-pdf` | |
| 10 | Player and team photos, team logos | To do | `feat/step-10-photos` | Blaze (Storage) |
| 11 | UI/UX theme and polish | To do | `feat/ui-theme` | Steps 3 to 10 |
| 12 | Built-in live streaming (Mux) alongside YouTube | Later | `feat/live-streaming` | Blaze, Mux account |
| 13 | Play Store public release | Later | `chore/release-*` | Real AdMob ids, contact email, dev/prod split |
| 14 | Profile and team foundations: locality, coarse location, skill, age group, formats, search opt-in; team `admins` | In review | `claude/project-thread-a82cln` | |
| 15 | Availability and posts: weekly availability, "need players" and "looking for a team" posts | In review | `claude/project-thread-d85yjd` | 14 |
| 16 | Nearby search: players, teams, tournaments, grounds within X km; grounds directory; Report button | To do | `feat/step-16-nearby` | 14, 15 |
| 17 | Requests: join a team, challenge a team (accepted challenge creates the match) | To do | `feat/step-17-requests` | 15; push alerts after Step 2 |
| 18 | Verification: phone-verified players, verified organisers, results confirmed by both captains | Later | `feat/step-18-verification` | Step 2, Blaze (SMS) |
| 19 | Tournament online registration (no fees yet) | To do | `feat/step-19-registration` | 7 |
| 20 | Tournament leaderboards and certificates with a check link | Later | `feat/step-20-certificates` | 6, 9 |
| 21 | Public player resume page and performance cards | Later | `feat/step-21-resume` | 6, 10 |
| 22 | Locality rankings from verified matches | Later | `feat/step-22-local-rankings` | 6, 14, 18 |
| 23 | Auto commentary (English and Hindi) and key moments | In review | `feat/step-23-commentary` | |
| 24 | Video highlights: each ball linked to its time in the YouTube stream | In review | `claude/project-thread-qtllsa` | 23 |
| 25 | AI match summaries in English and Hindi | Later | `feat/step-25-ai-summary` | Step 2, Blaze, AI API key |
| 26 | Trials and academy opportunities | Later | `feat/step-26-trials` | 18, 21 |

## Product modules and build order (decided December 2026)

The owner's six product modules map onto the steps above. Module 5 is not
defined yet and is skipped for now. Full feature map and design:
https://claude.ai/artifact/6WmbdPHTbSA8JPrrXL4cXk

| Module | Already built | Steps |
|---|---|---|
| 1 Local Cricket Finder | Tournament city and date only | 14, 15, 16, 17 |
| 2 Player and team management | Stats, squads, captain, playing XI | 2, 6, 8, 14, 15, 17, 18 |
| 3 Tournament management | Create, round robin, points table and NRR, sponsors, web page | 6, 7, 9, 19, 20 |
| 4 Player career and recognition | Player of the match, share card | 6, 9, 18, 21, 22, 24, 26 |
| 6 Live match experience | Ball-by-ball, live sharing, scorecard, YouTube streaming | 5, 12, 23, 24, 25 |

Decisions:
- **Easy, free-plan steps first.** Build everything that works on Spark, then
  move to Blaze for the server steps.
- **No payments for now.** Tournament registration (19) has no entry fees.
  Later option: UPI pay link with manual tracking, then a payment gateway once
  there is a registered business.
- **Minors stay out of nearby search.** Under-18 players never appear in
  player search; teams can still add them. Public profiles show an age group;
  a birth date, if asked, stays in `users/{uid}`.
- **Pune first.** The finder launches in Pune, with grounds and tournaments
  added by hand.
- No Aadhaar or ID uploads for verification.

Build order:
1. Spark, now: 4 (in progress), 5, 7, 9, 23, 24, 14, 15, 16, 17 (in-app
   requests list), 19. Step 14 merges before Step 6 starts (both touch
   players and teams).
2. Switch to Blaze: 2, 6, 8, 10, push alerts for 17.
3. 11 (UI polish), 13 (release).
4. 18, 20, 21, 22, 25, 12, 26.

## Step notes

### Step 4: super over and revised target (built)
- Engine: innings 2 and 3 are the first super over, 4 and 5 the next, and so
  on. `MatchConfig.oversFor(i)`, `quotaBalls(i)` and `maxWicketsFor(i)` give
  each innings its limits; `MatchState.targetFor(i)` its target. A super over
  is only opened when the match before it is tied.
- Match document: `inningsStarted` (replaces `secondInningsStarted`, which is
  still written for older app versions), `revisedOvers`, `revisedTarget`.
  `inningsSummaries[].quotaBalls` holds each side's allowed balls for NRR.
- Super overs are left out of player stats, awards and NRR.
- Par target: `RevisedTarget` in the engine, our own resource model, labelled
  "revised target". Follow-ups: reducing overs during the **first** innings
  (today only the chase can be cut, the owner can still edit `overs` before
  the match), and a "no result" when too few overs are possible.

### Step 5: partnerships and charts (built)
- Ball: optional `shotZone` (1 to 8, clockwise from straight down the ground,
  seen from behind the keeper; names in `ShotZones` are for a right hander).
  The scorer is asked after each scoring shot off the bat and can skip; the
  target icon in the scoring screen turns the question off on that phone.
- Engine: `InningsCharts.fromBalls` builds partnerships (stand per pair,
  ended by a wicket or retirement), runs and wickets per over (Manhattan,
  worm) and bat runs by zone per batter (wagon wheel), for every innings
  including super overs. `MatchState.balls` keeps the replayed balls.
- Match document: each `scorecard.innings[]` gets `overRuns`, `overWickets`,
  `partnerships` and, once a zone is picked, `wagon` (`[{name, zones}]`,
  because Firestore can't store a list in a list); `live.partnership` is the
  current stand. About 4 to 5 KB more on a 20-over match; no new reads.
- Follow-ups: batting hand on player profiles (mirror the wagon wheel labels
  for left handers), zone for no-ball runs off the bat, a per-batter filter
  on the web wagon wheel, and charts in the PDF export (Step 9).
### Step 14: profile and team foundations (built)
- Player fields `locality`, `geohash5`, `skill` (beginner, intermediate,
  advanced), `ageGroup` (under14, under16, under18, adult, over40), `formats`
  (tennisBall, leatherBall, boxCricket, t10, t20, longer), `discoverable`.
  Rules: `geohash5` is empty or exactly 5 characters; `discoverable` can only
  be true on your own profile with age group adult or over40. Search in
  Step 16 should query `discoverable == true`. No birth date is asked.
- Team fields `admins` (owner always included, at most 10), `recruiting`,
  `locality`, `geohash5`. Admins edit the squad and settings; only the owner
  changes admins or deletes. Teams without `admins` (older versions) still
  work through `ownerId`, and the owner's next save adds the list.
- "My teams" uses an OR query (`ownerId ==` or `admins array-contains`), so
  admins see the team too. No composite index needed.
- Areas: `lib/core/location/localities.dart` (Pune list with rough centres),
  `geohash.dart`, and `LocationService` (`geolocator`, approximate location
  permission only).
- Follow-ups: an admin can't yet add players by an "invite" (only owners
  pick admins from squad players who have an account); Marathi area names.

### Step 15: availability and posts (built)
- Player field `availability`: keys such as `sat_morning` (days `mon` to
  `sun`, parts `morning`, `afternoon`, `evening`, `night`; at most 28), so
  Step 16 can match a day with `array-contains`. `WeeklySlot` in
  `features/players/domain/availability.dart`.
- `posts/{id}`: `type` (`needPlayers`, `lookingForTeam`), `authorId`,
  `authorName`, `teamId`/`teamName` (need players only, author must be a
  team admin), `locality`, `geohash5`, `date`, `slot`, `format`, `skill`,
  `playersNeeded` (1 to 11), `note` (300 characters), `closed`,
  `expiresAt` (end of the match day, at most 32 days ahead), `createdAt`.
  Lists query `type ==` and `expiresAt >` now, so closing a post sets
  `expiresAt` to now. Readable by anyone signed in.
- `posts/{id}/replies/{uid}`: one per person, readable only by them, the
  author and the team's admins. The author sets `status` (`sent`,
  `accepted`, `declined`) and `answer`. A copy of the post's type, title and
  date is kept on the reply for the "My replies" list (collection-group
  query on `uid`).
- Rules block 10-digit numbers (spaces, dashes, dots, brackets and + are
  ignored) in notes, messages and answers. Only adults (age group `adult` or
  `over40`) post "looking for a team" or answer "need players".
- App: a Find tab (need players, looking for a team, mine), a post page with
  replies, and a weekly grid on the profile. Link `/p/<id>` opens a post.
- Follow-ups: a limit on posts per person (needs a counter or a server
  function), notifications for new replies and answers (after Blaze), a
  scheduled cleanup of old posts (after Blaze), "accept" adding the player to
  the squad (Step 17), team availability, and distance filters (Step 16).

### Steps 14 to 17: Local Cricket Finder (Module 1)
- Firestore has no distance query. Store a geohash and query a few ranges, then
  drop far results on the phone (Firebase "geo queries" guide;
  `geoflutterfire_plus` or a small helper).
- Privacy: players store only a 5-character geohash (about 5 km square) and a
  locality name, never exact GPS. Grounds and venues store exact points.
  Players appear only if `discoverable` is on and they are not under 18.
- Location from `geolocator` (Android permission) or a locality picked from a
  list.
- New fields (add only, old versions ignore them): `players.locality`,
  `geohash5`, `skill`, `ageGroup`, `formats`, `discoverable`, `availability`;
  `teams.admins`, `recruiting`, `locality`, `geohash5`. Team rules move from
  `ownerId` to `admins` while still accepting `ownerId` for old versions.
- New collections: `posts/{id}` (type, geohash5, date, slot, format, skill,
  `expiresAt`), `posts/{id}/replies/{uid}`, `teams/{id}/joinRequests/{uid}`,
  `grounds/{id}`, `reports/{id}`. Contact only through replies, never phone
  numbers. Expired posts are hidden by query; cleanup function after Blaze.
- Indexes: posts by type, geohash and date; grounds by geohash.

### Step 7: groups and knockouts (built)
- Tournament document (add-only fields): `groups` (`[{name, teamIds}]`, empty
  for one league), `qualifiersPerGroup` (0 = no knockouts), `knockoutSeeds`
  (team ids, best seed first, saved when the organiser starts the knockouts).
- Match document: `group` ("A") for group matches; knockout matches have
  `stage: "knockout"`, `koRound` (1 = first round) and `koSlot`. Knockout
  matches are left out of the points table.
- Engine `stages.dart`: `drawGroups` (snake seeding, or a random draw),
  `groupFixtures`, `knockoutSeeds` (all group winners above all runners-up,
  then points and NRR, so two groups give A1 v B2 and B1 v A2) and
  `Knockout.bracket` (top seeds get byes; with no result the higher seed goes
  through). The web page repeats the bracket logic in `hosting/live.js`.
- Knockout matches are created round by round, once both teams are known, so
  a match never has an unknown team.
- Entries: `tournaments/{id}/entries/{teamId}` (`teamName`, `shortName`,
  `ownerId`, `status` applied, approved or rejected). A team owner applies
  from the tournament's Teams tab; the organiser approves, which also adds the
  team to `teamIds` in the same batch. The share link is the invite.
- Follow-ups: matches still get a code when created (codes are part of the
  match identity in the rules); third-place match; let the organiser swap
  teams between groups or edit seeds; with three groups two teams from the
  same group can meet in the first knockout round.

### Step 19: tournament registration
- `tournaments/{id}/entries/{teamId}` with `status` (applied, approved).
  Extends Step 7's entries and invites with a public sign-up form. No fee fields
  until payments are decided.

### Steps 23 and 24: commentary and video links
- Commentary is generated from each ball by the engine in English and Hindi;
  keep only the last 6 lines in `matches/{id}.live.recent` so the match
  document stays small.
- Built in Step 23: `CommentaryWriter` (engine) runs inside
  `ScoringEngine.replay` and fills `MatchState.commentary`, one
  `CommentaryLine` per ball with `{playerId}` / `{team:id}` placeholders,
  resolved by `Commentary.resolve`. `live.recent` holds the 6 newest lines
  as `{seq, over, en, hi, key}`, newest first. The app's Commentary screen
  replays all balls (one read of the balls collection when opened). Each line
  carries `moments` (four, six, wicket, fifty, hundred, hat-trick, five
  wickets, end of innings) and its ball `seq`, ready for Step 24's video links.
- Follow-ups: shot direction and fielding position need new scorer inputs;
  more phrase variety and Marathi later.
- Built in Step 24: `matches/{id}.streamStartAt` (server time) is saved by
  the camera phone when it first goes live, and cleared when a new YouTube
  link is saved. Owner, active scorer and approved camera can set or clear it
  ("Video sync"). A ball's video second is its `at` minus `streamStartAt`
  minus 20 seconds (the scorer saves a ball after it is bowled), opened as
  `youtube.com/watch?v=<id>&t=<s>s` (`VideoLink` in
  `features/streaming/domain`, mirrored in `hosting/live.js`). The engine's
  `Ball` carries `at`; `editBalls` keeps it. The web page reads the balls only
  when the viewer taps "Show video highlights".
- Follow-ups: YouTube may open the live picture instead of the moment while
  the stream is still live; a stream stopped and restarted on YouTube's auto
  broadcast can make a second video (start time is kept from the first);
  a per-ball clip share card; highlights reel export after Blaze.

### Later steps (need Blaze)
- 18 verification: Firebase phone sign-in (SMS costs), `verified` flags set by
  server or admin only, `matches/{id}.confirmations` from both captains.
- 20 certificates: `certificates/{id}` written by the server, web page
  `/c/<id>` proves it is real.
- 25 AI summaries: a Cloud Function sends the final scorecard to an AI model
  and writes `matchSummaries/{id}`; API key as a Functions secret.

### Step 2: data and security (needs Blaze)
- Move career stats out of the app into a Cloud Function triggered on match
  completion; then remove the `stats` write path from `firestore.rules`.
- New collections from the architecture plan: `performances`, `headToHead`,
  `leaderboards`, `players/{id}/seasons`, `tournaments/{id}/stages`.
- App Check; `functions/index.js` alert function: raise `maxInstances`, add an
  idempotency key, don't re-alert after undo.

## Open follow-ups from the review (December 2026)

- Domain models still import `cloud_firestore` (Timestamp, DocumentSnapshot);
  move `fromDoc`/`toMap` into `data/*_mapper.dart` when a feature is touched.
- `AuthService.instance` and `Notifications.instance` singletons are still used
  directly; move to providers when touching those screens.
- Tournament fixtures still look up one match code per match (now in
  parallel and in batches of 400); creating codes when a match starts needs a
  rules change because `code` is part of the match identity.
- Matches left "live" forever if the scorer never taps Finish: auto-complete,
  plus a scheduled cleanup function after Blaze.
- Members and match codes are readable by any signed-in user.
