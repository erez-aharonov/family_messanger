# Family Messenger

A family-focused Android messenger prototype built with Flutter. Phone sign-in
and installation records use Firebase. The local prototype supports contact
matching, private one-to-one text/photo messages, and foreground voice/video
calls through Firebase emulators. These features are not enabled against
production Firebase.

## Run on Android

1. Install Flutter and the Android SDK.
2. Connect an Android phone with USB debugging enabled, or start an emulator.
3. From this folder, run:

   ```powershell
   flutter run
   ```

To build an APK that can be installed on Android phones:

```powershell
flutter build apk --release
```

The APK is written to `build\app\outputs\flutter-apk\app-release.apk`. Transfer
it to a phone and open it to install, or install over USB with:

```powershell
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

The generated release APK uses Flutter's debug signing configuration. Create a
release signing key before distributing through an app store.

## Firebase installation records

The app can store one installation record per verified phone number in
Firestore. It requires:

1. A Firebase project with Android configured for this app.
2. Phone Authentication enabled in Firebase Authentication.
3. An Android app package name of `com.familymessenger.family_messenger`.
4. `android/app/google-services.json` downloaded from Firebase.

Install records are written to `installed_users/{firebaseUid}` and contain:

- Verified phone number
- Firebase UID
- Installation timestamp
- Last-seen timestamp
- Android platform

The Firestore rules include member-only chat and call signaling access. They
are prototypes and have not been deployed. Do not deploy them to production
without a separate rules review and explicit approval.

## Local messaging, photos, and calls

These features are deliberately disabled against production. Contact matching
reads contacts only after the user taps **Find family members** and grants
Android contacts permission. It sends up to 500 normalized phone numbers to
the local Functions emulator; names stay on the device and submitted numbers
are not persisted.

Text messages are stored in Firestore and photos in Storage. Rules restrict
both to conversation members. Photos are limited to 10 MB. Chat content is
not end-to-end encrypted.

Calls use WebRTC with a public STUN server and no TURN relay. Calls require
both apps to be open, may fail on restrictive networks, and can expose a
caller’s network address to the other participant. Incoming-call notifications
while the app is in the background are not implemented.

Use Node.js 22, a JDK 25 or later (required by the installed Firebase CLI),
and the Firebase CLI. From the project root, start only the local services
with a demo project ID:

```powershell
Set-Location functions
npm install
npm test
Set-Location ..
firebase emulators:start --project demo-family-messenger --only auth,firestore,functions,storage
```

In another terminal, run the app with emulator routing enabled:

```powershell
flutter run --dart-define=USE_FIREBASE_EMULATORS=true
```

The Android emulator connects through `10.0.2.2` by default. For a physical
Android phone connected over USB, forward the emulator ports and set the host:

```powershell
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8080 tcp:8080
adb reverse tcp:5001 tcp:5001
adb reverse tcp:9199 tcp:9199
flutter run --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1
```

Emulator mode uses a demo Firebase project ID and routes Auth, Firestore,
Functions, and Storage to localhost, so it does not read or write production
Firebase data. Do not deploy Functions or rules without reviewing App Check,
Firestore/Storage rules, call signaling, and Firebase billing requirements.

## Invite family by SMS

Tap the invite button to open the phone's SMS app with a link to the latest
Android APK release. Choose recipients and send the message. APK releases are
published by tagging a commit with a `v*` version.
