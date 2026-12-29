# 3. Architecture

## Choices

Versions were checked on pub.dev on 29 December 2026. Pin what is current when you start, then commit `pubspec.lock`.

| Need | Choice | Why |
|---|---|---|
| App | Flutter 3.50.4 stable, Dart 3.14 | Current stable |
| 3D | `flutter_scene` 0.25.1 | Free, renders the game's own models (proved below), skinned animation, shadows, particles, and iOS and Android from one codebase |
| Sound | `flutter_soloud` 5.6.1 | Low latency, many voices, built for games |
| State | `ChangeNotifier` and `ValueListenable` from Flutter | One match controller and a few services do not need a framework |
| Live matches | `web_socket_channel` 3.0.3 | Allows an `Authorization` header on phones |
| Session | `flutter_secure_storage` 11.2.0 | Keychain and Keystore |
| Settings, progress | `shared_preferences` 2.5.6 and one JSON file | A few kilobytes; no database |
| Links | `app_links` 7.2.2 | `/r/CODE` opens the app |
| Sharing | `share_plus` 13.3.1 | System share sheet |
| Sign-in | `google_sign_in` 7.2.0, `sign_in_with_apple` 8.2.0 | Native sheets |
| Notifications | `firebase_messaging` 17.2.0 | Free. Added in phase 8, not before |
| Haptics | Flutter's `HapticFeedback` | Built in |

Do not add Flame, Riverpod, Bloc, Drift or an analytics kit unless a real problem calls for one.

## The 3D engine: what was proved, and what was not

A scratch app (not kept) was built with Flutter 3.50.4 and `flutter_scene` 0.25.1 as a **web** build and run in Chromium with software rendering:

![The game's ground and soldiers drawn by flutter_scene](spike-render.png)

| Checked | Result |
|---|---|
| The code-built ground, exported from three.js to GLB | Loads, vertex colours correct |
| The soldier: rig, skin and all nine clips | Loads; Wave and Idle_Shoot seen playing |
| Shadows from the sun | Yes |
| Coordinates | 0.25 is right-handed like three.js, so camera positions carry over unchanged |
| The web's compressed `soldier.glb` | Loaded with no error, but was not drawn, and the package source never mentions its compression extension. Treat it as unsupported and ship uncompressed models |

The soldiers are white because the web paints uniforms at load. The app needs those colours baked in (see Assets).

**Not proved: speed and correctness on a real iPhone or Android phone.** Phase 0 exists to settle that first. `flutter_scene` is also pre-1.0, with breaking changes between minor versions: pin it exactly, and keep every engine call inside `lib/field/` so it can be replaced. If phase 0 fails, the fallback is `thermion_flutter` 0.8.0 (Google's Filament renderer) behind the same interface.

Flutter GPU must be switched on, or nothing draws:

- iOS, `Info.plist`: `<key>FLTEnableFlutterGPU</key><true/>`
- Android, inside `<application>`: `<meta-data android:name="io.flutter.embedding.android.EnableFlutterGPU" android:value="true" />`
- While developing: `flutter run --enable-flutter-gpu`

After adding the package, run `dart run flutter_scene:init` and accept its agent skills. They describe the current API better than any model's memory.

## Folders

```
mobile/
  packages/engine/        pure Dart, no Flutter: rules, match, computer, drill, campaign
  lib/
    main.dart  app.dart
    net/                  api client, live match socket, session
    match/                match source interface, controller, event queue
    field/                everything that touches flutter_scene
    ui/                   theme, places, match console, notebook, sheets
    audio/  haptics/  services/
    l10n/
  assets/  models/ sounds/ fonts/ textures/ campaign.json
  test/  integration_test/
  tools/                  scripts that export models, sounds and test vectors from ../web
```

## How a match runs

```
Room on the server  --socket-->  RemoteMatch \
                                              > MatchSource --> MatchController --> console, notebook (widgets)
Dart engine on the phone  ---->  LocalMatch  /                        \-> EventQueue --> Field, sound, haptics
```

- **`MatchSource`** has `Stream<ServerMessage> messages`, `send(ClientMessage)`, `pause()`, `resume()`, `close()`. Live, computer, campaign, drill and replay all implement it. Nothing above it knows which is running.
- **`MatchController`** keeps the latest `state`, the typed guess and the pencil marks. State is the truth; events only drive the show.
- **`EventQueue`** plays one event at a time, as `enqueue()` does in `web/src/client/match.js`. If the app was in the background or the queue is more than one volley behind, drop the queue and draw the current state.
- **`Field`** is an interface with `volley`, `recon`, `sniper`, `smoke`, `draw`, `deploy`, `ending`, `travel` and `reset`, each returning a `Future`. Tests use a fake that finishes at once.
- Clocks: offset is the server's `now` minus the phone's. Countdown text reads the offset; the server alone decides time.

## The engine in Dart

Port `rules.js`, `game.js`, `ai.js` and `drill.js` to `packages/engine`, keeping function names and error texts so the two can be compared side by side.

**Prove the port, do not trust it.** `tools/vectors.mjs` imports the JavaScript engine, plays 2,000 seeded matches (random moves, timeouts, every order setting, last stands, time-ups) and writes each input with its events and both `view()` results. The Dart tests replay them and compare JSON exactly. Also check `score` for every pair of the 5,040 codes with a checksum. Randomness is passed in everywhere, with the same seeded generator in both languages. A rule change on the web regenerates the vectors, so the app's tests fail until it catches up.

The General picks among up to 350 guesses against the codes still possible. Time it on a slow phone, and move it to an isolate if it takes longer than a frame.

## Assets

Nothing is modelled again. `mobile/tools/` exports from the web game:

1. **`models.mjs`** opens the local web game in Playwright, reaches the scene through `window.__app`, and writes GLB files with three.js's `GLTFExporter`. This route was tried on the ground and the cannon and works. The page's security policy blocks injected scripts, so the browser context needs `bypassCSP: true`.
2. **The soldier** comes from `web/models/soldier.glb`: remove compression and quantisation with gltf-transform, then bake two uniforms into vertex colours from `UNIFORM`, `SKIN` and `RIFLE` in `scene/army.js` using each vertex's `_PART` number.
3. **Flat shading**: the web's ground is flat-shaded by its material. Export it with unshared vertices and face normals, or it comes out smooth, as in the picture above.
4. **Painted textures** (banner, planks, nameplates, paper, wood) are saved from their canvases as PNG at the size used.
5. **`sounds.mjs`** renders each name in `web/src/client/audio.js` through an `OfflineAudioContext` to a file, with three takes for sounds that use chance (booms, impacts, voices). `Sfx` makes its own context today, so it needs a small change to accept one. Music becomes loops for each mood.

Written again in Dart: sky, embers, smoke, flags, camera, choreography. The web's shaders do not carry over.

Whole-field budget, from the current web scene: 174,000 triangles in total, of which the web draws at most 121,000 in 40 calls on a phone. Stay at or under those.

## Speed

- 60 fps on a mid-range Android phone from about 2022, measured in profile mode. Name the exact test phone in the phase 0 notes.
- Warm every shader behind the loading bar with `scene.warmUp`, so the first volley does not stutter.
- Instance sandbags, helmets, rifles and debris. Mark the trench and ground as static for shadows.
- Graphics setting: Auto, Sharp, Fast. Auto lowers the render scale first, then shadows.
- Stop drawing when a sheet covers the field or the app is in the background. Target under 12% battery for 30 minutes of play.

## Server changes

Same Worker, same database, same rooms. Every change **adds** to the API so the web game keeps working. The web tests must stay green after each one.

| Change | Detail | Phase |
|---|---|---|
| Token sessions | `currentPlayer()` also reads `Authorization: Bearer`. `enlist` and `login` return the token only when the request has `X-Client: app`. The browser keeps its HttpOnly cookie | 5 |
| Version check | `GET /api/app` returns the oldest supported version. Old apps get an "update" notice | 5 |
| Delete account | `POST /api/account/delete`: remove sessions, links and push tokens, and rename the player to a random name so old opponents keep their history. Both stores require it | 5 |
| Rate limits | On `login`, `enlist` and `password`, which have none today | 5 |
| Event numbers | Each room event gets a rising `n`, so a phone that reconnects knows what it missed | 5 |
| Google, native | `POST /api/auth/google/token`. This token arrives from the phone, not from Google, so **its signature must be checked** against Google's keys, along with issuer, audience and expiry. The current shortcut in `google.js` is not safe here | 7 |
| Apple | `POST /api/auth/apple/token`, same checks, new `players.apple` column. Apple expects a private sign-in option beside Google | 7 |
| Daily code | `GET /api/daily`, `POST /api/daily/guess`. The code comes from an HMAC of the UTC date with a server secret. One row per player per day | 7 |
| Name filter, report, block | Callsigns are seen by strangers, so stores expect it | 7 |
| Push | `devices` table; the Worker calls Firebase's HTTP API | 8 |
| Room links | `/.well-known/` files for iOS and Android | 8 |
| Letters | Orders gain `pace: "post"`. The rooms' 30-minute expiry must follow the turn length instead | 9 |
| Ranked | `rating` on players, updated in the same batch that records the match | 9 |

Database changes are new columns or tables only, each in its own numbered file, tried on the local database first. **Only the owner runs anything against production.**

iQLY postbacks carry on as they are for the web. The app does not collect referral codes.

## Cost

| Item | Cost |
|---|---|
| Server | Free Cloudflare plan, as now. Rooms still sleep between moves |
| Notifications, crash reports | Free (Firebase) |
| Builds | Free on GitHub's standard runners while the repository is public, macOS included |
| Apple developer account | 99 US dollars a year |
| Google Play account | 25 US dollars, once |

Check store prices and free limits again before launch.

## Tests

| Kind | Covers |
|---|---|
| Engine | The 2,000 replayed matches; the scoring checksum; the computer never makes an illegal move |
| Controller | Reconnects mid-volley, app sent to the background, duplicate and late events |
| Widgets | Console at 320, 390 and 430 wide, large text, semantics |
| Pictures | Key screens compared against saved images |
| Live | Against `wrangler dev`: an app player and a scripted opponent play a full match and a rematch |
| Devices | One iPhone and one mid-range Android phone before every release |

CI runs `dart format`, `flutter analyze`, the engine and widget tests, and the web's own `npm test` on every push.

## Risks

| Risk | What we do |
|---|---|
| The 3D engine is too slow or broken on a real phone | Settled in phase 0, before anything is built on it |
| `flutter_scene` breaks between versions | Exact pin; one folder touches it |
| Rules drift between web and app | Shared test vectors |
| Too few players for quick match | Web and app share the queue; practice while waiting; letters |
| An old app meets a new server | Additive API, version check |
| Store rejection | Delete account, Apple sign-in, report and block are in the plan |
