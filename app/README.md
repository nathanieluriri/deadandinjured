# Dead & Injured for Android

The Flutter version of the game in `web/`. So far it holds one thing: a speed test that plays the
battle on a real phone and says whether the phone keeps up.

The battle isn't drawn in 3D on the phone. `tools/pictures` runs the web game's own scene code,
films each camera shot, and writes one background and one sheet of soldiers, digits, smoke and
sparks per shot to `assets/battle`. The app lays those out in two or three draw calls a frame.

## Build

    flutter build apk --release --target-platform android-arm,android-arm64

GitHub builds the same file on every push that touches this folder (the `apk` download of the
`app` workflow).

## Make the pictures again

After a change to the web game's scene, camera shots or soldiers:

    cd tools/pictures && npm install && npm run build

`PREVIEW=/some/folder npm run build` also writes PNGs to look at.
