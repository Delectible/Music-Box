# Roadie: notes for Claude

A simple, customisable music player for car screens (Flutter, Android first).
How we work: the Development Method. At the start run `docs/method/catch_up.sh`, commit what
it brought, read `docs/method/METHOD.md`. `LESSONS.md` beside it says what to read before
which work. This page wins where they differ.

## This project
- Planner: https://claude.ai/artifact/Sz86ZNAbxrdVG66cyNQLqw. Do a round at the start (its
  README).
- Tests on: the owner's car head unit (Android 10, landscape 1280x720, MTC platform) and his
  phone, often low on usage: batch tweaks, run only the tests that matter.
- Repo: Delectible/Music-Box. Work on the session branch.
- Big changes: ask first. Open-ended visual changes: show 2–3 screenshot options before
  building (`SHOTS=dir flutter test test/screens_test.dart`).
- Tests: while iterating, only `flutter analyze` plus a screenshot test when a look needs
  checking. The full suite runs once, on "push".
- **"push"** = testing: open planner bugs fixed or tried (METHOD.md, Bugs), full suite, then
  fast-forward onto `main` (`git fetch origin main && git merge-base --is-ancestor
  origin/main HEAD && git push origin HEAD:main`). Every push to `main` runs
  `.github/workflows/build-apk.yml`: analyze + test, then the APK on Releases (`build-<n>`,
  what the in-app updater installs) and, once the `PLAY_SERVICE_ACCOUNT_JSON` secret is set,
  Play internal testing. Then send_later ~20 min, check the run, and PushNotification:
  version, build, one line of what's new (or the failure). A "push" relayed by the Dingo
  Digital hub session, quoting Luca word for word, counts the same (owner's go-ahead,
  2026-12-23); report the result back to the hub.
- **"publish"** = Play production: push first if needed, wait for that build to reach
  internal testing, then run `promote-production.yml` (build number empty = newest
  internal; no rebuild).
- User-visible change: bump `pubspec.yaml` version+build and `AppInfo.version`; set
  `AppInfo.latest` (plain words).
- Commit messages plain: no session links, no Co-Authored-By.
- Checks: `flutter analyze`, `flutter test` (SDK may be at `/tmp/flutter/bin`; set
  `FLUTTER_ROOT`). `dart format -l 110` on changed files only. Flutter stays at 3.47.9.

## Design rules
- Car first: landscape at ~1280x720, touch targets 56dp+, big type, works at arm's length.
  Phone portrait must still work.
- Animations are short (200–450 ms) and all go through `motion()` so the Animations switch
  turns them off.
- Assets are fine where they help (GPU shaders live in `shaders/`); placeholder covers are
  drawn in code.
- No real brand names in the app or listings.

## Never
- Changing `com.dingo.roadie`; deleting `AndroidManifest.xml`,
  `android/app/build.gradle.kts` or `MainActivity.kt`.
- Committing signing keys (only the public test key `android/app/roadie-test.jks` is in the
  repo). The sideloaded APK is signed with Android's public platform test key, downloaded and
  fingerprint-checked by CI at build time.

## Map
- `docs/DEVELOPMENT.md`: setup and structure.
- `docs/NOTES.md`: read the matching section before changing an area.
- `docs/CHANGELOG.md`: every request, numbered; new ideas go there too.
