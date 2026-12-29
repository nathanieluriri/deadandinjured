# Dead & Injured

The live game is in `web/` (see `web/README.md`).

## Redesign: planned, not built

- The plan is `web/design/redesign-requests.md`. Read all of it before any work on the game's interface, title screen, end screens or match rules. Build nothing from it until the owner says go, then follow its build plan in order, starting with phase 0.
- The reference screenshots in `web/design/references/` are kept in the repository on purpose, at the owner's request, so they can be analyzed properly. Open and study every image itself, at full size, alongside its description, before designing or building. Never delete, move, compress or replace them. The folder's `README.md` explains how to study them.

## Flutter app: being built

- The plan is in `mobile/`. Start with `mobile/README.md` and read all four documents in `mobile/docs/` before any work on the app, then follow `mobile/docs/04-build-plan.md` in order. Progress and measurements are in `mobile/docs/build-notes.md`.
- Work in `mobile/` is not held back by the web redesign's "wait until the owner says go" rule above. The app's own stops are the phases marked **Owner**.
- `web/src/shared/` is the truth about the rules. Server changes for the app only add to the API, and the web tests must keep passing.
