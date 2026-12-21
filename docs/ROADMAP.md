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
| 4 | Super over and revised target (reduced overs, D/L-style par) | Next | `feat/step-4-super-over` | |
| 5 | Partnerships, wagon wheel, Manhattan and worm charts | To do | `feat/step-5-charts` | |
| 6 | Player career page and leaderboards | To do | `feat/step-6-career` | Step 2 for server stats |
| 7 | Tournaments: groups, knockouts, points table and NRR | To do | `feat/step-7-stages` | |
| 8 | Head-to-head comparison | To do | `feat/step-8-head-to-head` | Step 2 |
| 9 | Export scorecard and tournament PDF | To do | `feat/step-9-pdf` | |
| 10 | Player and team photos, team logos | To do | `feat/step-10-photos` | Blaze (Storage) |
| 11 | UI/UX theme and polish | To do | `feat/ui-theme` | Steps 3 to 10 |
| 12 | Built-in live streaming (Mux) alongside YouTube | Later | `feat/live-streaming` | Blaze, Mux account |
| 13 | Play Store public release | Later | `chore/release-*` | Real AdMob ids, contact email, dev/prod split |

## Step notes

### Step 4: super over and revised target
- The engine replays balls into innings; today it only knows innings 0 and 1
  (`packages/cricket_engine/lib/src/engine.dart`, replay creates a second innings
  only). Super over = innings 2 and 3 with 1 over and 3 players (2 wickets),
  batting order reversed; a tied super over can repeat.
- Revised target: add `revisedOvers` and `revisedTarget` to `MatchConfig` and to
  the match document; the chase uses them for "need X from Y" and the result.
  Offer a simple par calculation for rain-shortened games; true DLS tables are
  licensed, so label it "revised target" and let the scorer edit it.
- `hosting/live.js` duplicates points-table/NRR logic from
  `packages/cricket_engine/lib/src/points_table.dart`; NRR must use revised
  overs in both.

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
- `generateRoundRobin`: one code query per fixture and a 500-write batch limit;
  replace with stages in Step 7 and create codes when a match starts.
- Tournaments can only add the organiser's own teams (entries/invites in Step 7).
- Matches left "live" forever if the scorer never taps Finish: auto-complete,
  plus a scheduled cleanup function after Blaze.
- `editBalls` drops the ball's original `at` time.
- Members and match codes are readable by any signed-in user.
