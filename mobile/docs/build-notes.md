# Build notes

## Phase 0: the field on a phone. Waiting for the owner's phones

Built: the ground, the props, both squads in uniform (eight soldiers, each animating), both cannons, sun with real shadows, dusk sky, fog, smoke, and the `home` camera. A panel shows frames per second, time and memory. **Copy results** puts a minute-by-minute report on the clipboard.

| Smoke up | Smoke lifted |
|---|---|
| ![](phase-0-smoke.png) | ![](phase-0-clear.png) |

These pictures come from a browser with software rendering, so they show the look and not the speed.

| Finish line | State |
|---|---|
| Profile mode on a real iPhone and a mid-range Android phone | Not done, needs the phones |
| 60 fps with eight soldiers animating and smoke up | Not measured |
| Ten minutes with no crash and no steady rise in memory | Not measured |
| Decision: `flutter_scene` or the fallback | Waits for the numbers |

### How to run it

Android: install the profile APK, or plug the phone in and run `flutter run --profile` in `mobile/`.
iPhone: on a Mac with Xcode, run `flutter pub get` in `mobile/`, open `ios/Runner.xcworkspace`, choose your team under Signing, then `flutter run --profile`.

Then:

1. Leave it alone for ten minutes with the smoke up. The screen stays on.
2. Tap **Copy results** and send the text.
3. If it ran under 60 fps, tap **Go fast**, wait a minute, and copy again.

Pass: about 60 fps or more each minute, under 1% late frames, and a last-minute memory figure close to the second minute's.

### Found on the way

- The web draws a soft blob under each man. The app uses real shadows: two cascades out to 48 m. If the Android phone struggles, drop these first.
- `tools/models.mjs` imports the web's own scene code in Node, so the browser route in the architecture document is not needed for models.
- Soldier skin is its own part of the model, so two files dress all eight men.
- Models total 3.3 MB before packaging, 1.8 MB of it the flat-shaded ground.

## Phase 1: the engine in Dart. Done except the phone timing

| Finish line | Result |
|---|---|
| 2,000 recorded matches replay identically | Pass: 91,846 moves, comparing events, both players' views, the full state, the next wake-up and the closest-side ruling |
| Scoring checksum over all 5,040 x 5,040 pairs | Pass |
| The General's slowest move on a phone | Not measured. The field test times it and adds it to the copied results |
| The web's `npm test` | Pass: 51 of 51 |

Also checked: saving and resuming on every one of those moves, 300 recorded games by the three commanders, and every step of the drill.

- The General's slowest move took 14.6 ms on the build machine, close to a whole frame, so the app runs the computer in an isolate.
- The General can choose a different guess from the web's when two are worth the same to the last decimal place. The test allows only that.
- The first 20 matches carry full states for debugging. The rest carry a 32-bit checksum for each move, which keeps the file at 1.6 MB.
- After a rule change on the web: `node mobile/tools/vectors.mjs`, then `dart test` in `packages/engine`.
