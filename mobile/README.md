# Dead & Injured, the Flutter app

**Status: built.** Android, iOS, Windows, macOS, Linux and web come from this one project. What was tested, and what still needs the owner, is in [`docs/build-notes.md`](docs/build-notes.md). How to sign, ship and patch it is in [`docs/release.md`](docs/release.md).

Read in this order:

1. [`docs/01-product.md`](docs/01-product.md): what the app is, what it must do better than the web game, and what is out of scope
2. [`docs/02-design.md`](docs/02-design.md): every screen, the match layout, touch, motion, sound, accessibility
3. [`docs/03-architecture.md`](docs/03-architecture.md): packages, code structure, the 3D field, assets, server changes, tests
4. [`docs/04-build-plan.md`](docs/04-build-plan.md): ten phases, each with a finish line
5. [`docs/PROMPT.md`](docs/PROMPT.md): prompts to paste into a coding agent

The live web game in [`../web`](../web) is the source of truth for rules, server behaviour and art. The app joins the same rooms, accounts and leaderboard, so phone and browser players can fight each other.

## Working on it

| Task | Command |
|---|---|
| Run the app | `flutter run --profile` (add `-d windows`, `-d macos`, `-d linux` or `-d chrome`) |
| Run it against a local server | `npx wrangler dev` in `web/`, then `flutter run -d linux --dart-define SERVER=http://127.0.0.1:8787` |
| Phone speed test | `flutter run --profile --dart-define FIELD_TEST=true` |
| Test the rules, campaign and career | `cd packages/engine && dart test` |
| Test every screen size and a whole match | `flutter test` |
| Test online play against a local server | see the top of `test/online_test.dart` |
| Export soldiers, ground and props | `node tools/models.mjs` (after `npm ci` in `web/`) |
| Export the trench, flags, planes and digits | `node tools/extras.mjs` |
| Export the sounds | `node tools/sounds.mjs` |
| Redraw the icons | `node tools/icons.mjs` |
| Record new test matches after a rule change | `node tools/vectors.mjs` |

## Where things are

| Folder | What it holds |
|---|---|
| `packages/engine` | Rules, computer players, campaign, ranks and medals. Plain Dart |
| `lib/field` | The 3D world. Nothing outside it touches `flutter_scene` |
| `lib/match` | The match: where it comes from, the controller, the console, the notebook, the end |
| `lib/menu` | Every place outside a match |
| `lib/net`, `lib/career`, `lib/audio`, `lib/platform` | Server, saved progress, sound, sign-in and patches |

The engine is `flutter_scene`, not Flame: Flame draws 2D, and this game's world is 3D. Shorebird works with either, because it patches Dart.
