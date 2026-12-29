# Dead & Injured, the Flutter app

**Status: phase 1 is built; phase 0 waits for speed tests on real phones.** Results so far are in [`docs/build-notes.md`](docs/build-notes.md). This folder holds the plan and the code for the iOS and Android app.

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
| Run the app | `flutter run --profile` |
| Test the rules engine | `cd packages/engine && dart test` |
| Export models from the web game | `node tools/models.mjs` (after `npm ci` in `web/`) |
| Record new test matches after a rule change | `node tools/vectors.mjs` |
