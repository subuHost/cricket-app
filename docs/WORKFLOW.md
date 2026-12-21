# How we work

This app will grow into many modules built in parallel, so every change goes
through the same path: **branch → small commits → pull request → checks → squash
merge**. `main` is always working and always releasable.

## 1. Branches

`main` is protected. Nobody pushes to it directly; everything arrives through a
pull request (PR) whose checks pass.

| Branch prefix | Use for | Example |
|---|---|---|
| `feat/` | A new feature or roadmap step | `feat/step-4-super-over` |
| `fix/` | A bug fix | `fix/undo-innings-break` |
| `chore/` | Tooling, CI, dependencies, refactors with no behaviour change | `chore/dev-workflow` |
| `docs/` | Documentation only | `docs/setup-blaze` |
| `hotfix/` | An urgent fix to a released version (see section 5) | `hotfix/1.2.1-crash-on-start` |

Rules:
- Branch from the latest `main`. Names are lowercase with hyphens.
- **One branch per roadmap step or module.** A big step may be split into a few
  PRs (for example `feat/step-7-groups-data` then `feat/step-7-groups-ui`), but
  each PR must leave `main` working.
- Keep branches short-lived (days, not weeks). Before opening the PR, and
  whenever `main` moves, bring the branch up to date:
  `git fetch origin && git rebase origin/main`.
- The branch is deleted automatically after merge.

## 2. Commits

We use [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <what changed, imperative, under 72 chars>

<why, and anything a reviewer should know>
```

- **type:** `feat`, `fix`, `refactor`, `perf`, `test`, `docs`, `chore`, `ci`, `build`
- **scope:** the module touched: `engine`, `matches`, `scoring`, `tournaments`,
  `teams`, `players`, `auth`, `streaming`, `notifications`, `stats`, `rules`,
  `web`, `functions`, `l10n`, `ci`, `deps`
- Breaking data changes (a Firestore field renamed or removed, a rules change
  that blocks old app versions) add `!` after the scope and a
  `BREAKING CHANGE:` line in the body explaining the migration.

Examples:
```
feat(engine): add super over as innings 3 and 4
fix(scoring): reopen 1st innings when its last ball is undone
test(rules): cover tournament match creation by non-organisers
feat(rules)!: move phone numbers out of player profiles
```

Each commit should build and pass tests on its own. PRs are **squash merged**,
so the PR title becomes the commit on `main`: write the PR title in the same
Conventional Commit format.

## 3. Pull requests

Every PR uses the template in `.github/pull_request_template.md`. Before asking
for a merge:

1. `flutter analyze` shows no issues and `dart format` has been run.
2. `flutter test` and `(cd packages/cricket_engine && dart test)` pass.
3. If `firestore.rules` changed: add or update tests in
   `tools/rules-test/rules.test.js` (CI runs them on the Firestore emulator).
4. If Firestore fields, collections or indexes changed: update
   `firestore.indexes.json` and say in the PR what must be deployed
   (`firebase deploy --only firestore,hosting,functions`).
5. New user-facing text has a Hindi entry in `lib/core/l10n/strings.dart`.
6. `CHANGELOG.md` (Unreleased section) and `docs/ROADMAP.md` are updated.

GitHub runs two required checks on every PR: **check** (analyze plus app and
engine tests) and **rules** (security rules on the emulator). A PR can only
merge when both pass.

The owner (subu) merges. Claude opens PRs and fixes review comments and failing
checks but does not merge.

## 4. Versions and releases

- Version lives in `pubspec.yaml` as `major.minor.patch+build`. The build number
  goes up by one for every upload to the Play Store.
- Each roadmap step adds a minor version (1.2, 1.3 ...); bug-fix-only releases
  add a patch (1.2.1).
- To release: open `chore/release-1.3.0` that bumps the version and moves the
  Unreleased notes in `CHANGELOG.md` under the new version. After merge, tag
  `main`: `git tag v1.3.0 && git push origin v1.3.0`, then build and upload as in
  `RELEASE.md`.

## 5. Hotfixes

For an urgent fix to what is on the Play Store: branch `hotfix/<version>-<slug>`
from the release tag, fix, PR into `main`, release a patch version and tag it.

## 6. Data changes need care

Old app versions keep running on people's phones after a release, and they all
share one database. So:

- Add new Firestore fields instead of renaming; read old and new for one release
  before dropping the old one.
- Security rule changes must still allow what the current Play Store version
  does, or ship together with a forced update.
- For now there is one Firebase project (`local-cricket-8713d`). Before the
  public launch we add a separate dev project and app flavors (see
  `docs/ROADMAP.md`).

## 7. Working with Claude across threads

Long chats lose track of details, so each piece of work gets its **own thread**:

- One thread per roadmap step or module, named after the goal
  ("Build super over and revised targets").
- Each thread starts by reading `CLAUDE.md` (conventions) and
  `docs/ROADMAP.md` (what is done, what is next, design pointers). Nothing else
  from older threads is needed.
- The thread works on its own branch, opens a PR, and in that PR marks its step
  in `docs/ROADMAP.md` as done and notes any follow-ups.
- Two threads may run at once only if they touch different modules. Shared files
  (`lib/core/l10n/strings.dart`, `lib/core/providers.dart`, `firestore.rules`,
  `firestore.indexes.json`) are edited by appending, and the later PR rebases on
  `main` before merge.
- Decisions that change direction (pricing, data model, plan upgrades) are
  written into `docs/ROADMAP.md` or `docs/decisions/` so the next thread sees
  them.
