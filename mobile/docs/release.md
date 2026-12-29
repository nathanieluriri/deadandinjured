# Release guide for the owner

Everything here needs your accounts or touches production, so none of it has been run.

## 1. Update the server

The app plays online against today's server only after this update, because the app signs in with a token and browsers use a cookie. The website keeps working as it does now.

In `web/`, in this order:

```sh
npx wrangler d1 execute dead-and-injured --remote --file sql/002-app.sql   # adds one column and two tables, changes nothing else
npm test
npm run deploy
```

Run the SQL once. A second run stops at the first line because the column is already there.

## 2. Test on your phones first

```sh
flutter run --profile --dart-define FIELD_TEST=true
```

Leave it for ten minutes, then press **Copy results**. Aim for about 60 fps and flat memory. Then play a few battles in a normal build.

## 3. Android

```sh
keytool -genkey -v -keystore ~/upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `mobile/android/key.properties` (git ignores it) and keep a backup of both files somewhere safe:

```
storeFile=/full/path/to/upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Then `flutter build appbundle --release`. Without that file, release builds use the debug key and Google Play refuses them.

## 4. iPhone and Mac

On a Mac: open `ios/Runner.xcworkspace`, choose your team under Signing, then `flutter build ipa`. The same for `macos/Runner.xcworkspace` and `flutter build macos`.

## 5. Windows and Linux

`flutter build windows --release` or `flutter build linux --release`, or download the builds from the App workflow on GitHub. Ship the whole folder, not only the program. Windows warns about unsigned programs until you sign them or publish through the Microsoft Store.

## 6. Shorebird patches

Shorebird replaces the app's Dart code on phones that already have it. It cannot change models, sounds, native code or plugins: those need a new release.

```sh
curl --proto '=https' --tlsv1.2 https://raw.githubusercontent.com/shorebirdtech/install/main/install.sh -sSf | bash
cd mobile
shorebird login
shorebird init            # writes shorebird.yaml with your app's ID; commit it
shorebird release android # this build goes to the store
shorebird patch android   # later, for a fix
```

- The build you upload to the store must come from `shorebird release`. A plain `flutter build` can never be patched.
- Check that Shorebird supports Flutter 3.50.4 before the first release: `shorebird flutter versions list`.
- The app looks for a patch at launch and starts it at the next launch, never during a match. The settings page shows the patch number.
- To do it from GitHub: create an API key in the Shorebird console, add it as the secret `SHOREBIRD_TOKEN`, then run the **Shorebird** workflow. Android also needs `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEY_PROPERTIES` (with `storeFile=upload.jks`). iPhone releases are simpler from your own Mac, where the signing is.

## 7. Optional switches

| To turn on | Set |
|---|---|
| Google sign-in | Worker variable `GOOGLE_APP_CLIENT_IDS`; build with `--dart-define GOOGLE_SERVER_CLIENT_ID=...` and, for Apple devices, `GOOGLE_IOS_CLIENT_ID=...` plus its reversed ID as a URL scheme in `Info.plist` |
| Apple sign-in | Worker variable `APPLE_CLIENT_IDS=com.uririnathaniel.deadandinjured`; the capability in Xcode; build with `--dart-define APPLE_SIGN_IN=true`. Apple requires this one if Google is on |
| Invite links that open the Android app | Worker variable `ANDROID_CERTS` with the SHA-256 fingerprint from Play Console |
| Invite links that open the iPhone app | Worker variable `APPLE_TEAM_ID`; the Associated Domains capability with `applinks:dead-and-injured.uririnathaniel.workers.dev` |
| A message on the app's first screen | Worker variable `APP_NOTICE` |
| Ask old versions to update | Worker variable `APP_OLDEST` with the lowest build number that may play online |

## 8. Store forms

- **Privacy text**: [`privacy.md`](privacy.md). Put it on a public page and give both stores its address.
- **Data collected**: callsign, match results, reports about other players. No ads, no tracking, no location, no contacts.
- **Account deletion**: in the app, dog tag, **Delete my account**.
- **Age rating**: cartoon violence with toy soldiers, no blood. Players can only send six fixed shouts, and can mute, block and report.
- **Reports**: read them with `npx wrangler d1 execute dead-and-injured --remote --command "SELECT * FROM reports ORDER BY id DESC LIMIT 50"`.
