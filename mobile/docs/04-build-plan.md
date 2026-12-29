# 4. Build plan

> The owner later asked for the whole app without stops, on every operating system, with Shorebird patches. The **Owner** phases below were built straight through; what still needs the owner is listed in [`release.md`](release.md) and [`build-notes.md`](build-notes.md).

Work in order. A phase is done only when every line under **Finish line** has been checked by running it. Record results, measurements and pictures in `mobile/docs/build-notes.md`, and stop for the owner at each phase marked **Owner**.

## Phase 0: prove the engine on a phone (Owner)

Build the smallest app: the ground, eight soldiers in uniform, sun and shadows, one cannon, smoke, and the `home` camera shot.

**Finish line**
- Runs in profile mode on a real iPhone and a real mid-range Android phone. Phone models and frame times are written down.
- 60 fps with all eight soldiers animating while smoke is up.
- Ten minutes of running with no crash and no steady rise in memory.
- Decision recorded: `flutter_scene`, or the fallback.

An emulator or a browser does not count. If the agent has no phone, it builds the app, writes the exact steps to run it, and waits for the owner's numbers.

## Phase 1: the engine in Dart

`packages/engine`, `tools/vectors.mjs`, the computer, the drill.

**Finish line**
- All 2,000 recorded matches replay with identical results. The scoring checksum matches.
- The General's slowest move is timed on a phone.
- The web's `npm test` still passes.

## Phase 2: a whole match, plain field

The project, theme tokens, fonts, the match console and notebook, `MatchController`, `LocalMatch`, and a still picture in place of the field.

**Finish line**
- A full match against each commander: draw, deploy, every supply, last stand, time-up, end, rematch.
- The last three volleys are visible while typing, at 320, 390 and 430 wide.
- Playable with a screen reader and at 1.6 times text size.

This is the first version worth handing to a friend. Play it before going on: if the console is not better than the web game's, fix it now.

## Phase 3: the field comes alive

Asset export scripts, both squads, cannons, volleys, deaths and wounds, smoke, recon, sniper, the draw, the endings, sound, haptics.

**Finish line**
- Every server event has its scene, matching the web game's beat for beat.
- 60 fps on the phase 0 phones through a full match, with no stutter on the first volley.
- Pausing a solo match freezes everything; the app coming back from the background draws the right state.

## Phase 4: the trench (Owner)

The places, camera journeys, orders, commanders, manual, boot camp, the way in.

**Finish line**
- Every place reachable and usable, with no cut between them, and a proper reduced-motion version.
- Fresh install to first shot in under 60 seconds.
- No text cut off and no tags overlapping at any test size.

## Phase 5: live matches

Server changes marked 5, sessions, rooms, quick match, reconnecting, leaderboard.

**Finish line**
- App against web, both ways round: friend room, quick match, rematch, leaving, three misfires.
- Aeroplane mode for 20 seconds in the middle of a volley recovers to the right state.
- The web's own API and browser tests pass unchanged.
- The owner has reviewed and deployed the server changes.

## Phase 6: campaign and progress

Battles as data, the map table, ranks, medals, kit, replays.

**Finish line**
- All 24 battles can be won, shown by an automated player as well as by hand on the first and last of each front.
- Progress survives an update and a restart. A replay ends in exactly the recorded state.

## Phase 7: daily code and accounts (Owner)

Daily code, streaks, sharing, Google, Apple, deleting an account, report and block.

**Finish line**
- The daily answer cannot be read from any response before the try is over.
- A forged, expired or wrong-audience sign-in token is refused, with a test for each.
- Signing in on a second phone brings the callsign and record.

## Phase 8: links, notifications, release (Owner)

Room links, QR codes, push, icons, store pages, privacy form, test groups, crash reports.

**Finish line**
- A room link opens the app when installed and the web game when not.
- TestFlight and Play testing builds installed by at least five people, their problems fixed.
- The budgets in the architecture document are met and written down. Then release 1.0.

## Phase 9: after launch

Letters, then ranked once quick match regularly finds a person within a minute. Plan each in its own document first.

## Decisions for the owner

The build goes ahead with the default unless the owner says otherwise.

| # | Question | Default | Needed by |
|---|---|---|---|
| 1 | App identifier | `com.uririnathaniel.deadandinjured`. It cannot change after release | Phase 0 |
| 2 | Oldest phones | iOS 16, Android 10, or higher if the packages require it | Phase 0 |
| 3 | Test phones | One iPhone and one mid-range Android phone the owner has | Phase 0 |
| 4 | Portrait only at launch? | Yes | Phase 2 |
| 5 | Free with no purchases at launch? | Yes; cosmetic kit could be sold later | Phase 8 |
| 6 | A custom domain before room links ship? | Stay on the current address. Links printed in the wild are hard to move later | Phase 8 |
