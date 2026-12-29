# Dead & Injured

The live game is in `web/` (see `web/README.md`).

## Redesign: planned, not built

- The plan is `web/design/redesign-requests.md`. Read all of it before any work on the game's interface, title screen, end screens or match rules. Build nothing from it until the owner says go, then follow its build plan in order, starting with phase 0.
- The reference screenshots in `web/design/references/` are kept in the repository on purpose, at the owner's request, so they can be analyzed properly. Open and study every image itself, at full size, alongside its description, before designing or building. Never delete, move, compress or replace them. The folder's `README.md` explains how to study them.

## Flutter app: built

- The app is in `mobile/`, one project for Android, iOS, Windows, macOS, Linux and web. Start with `mobile/README.md`. What was tested and what is left is in `mobile/docs/build-notes.md`; signing, stores and Shorebird are in `mobile/docs/release.md`; the reasons behind the design are in the four plan documents in `mobile/docs/`.
- Work in `mobile/` is not held back by the web redesign's "wait until the owner says go" rule above.
- `web/src/shared/` is the truth about the rules. Server changes for the app only add to the API, and the web tests must keep passing.
