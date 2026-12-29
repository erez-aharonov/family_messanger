# Family Messenger

A family-focused Android messenger demo built with Flutter. It includes sample
conversations, searchable chats, family contacts, recent calls, and a working
local message composer. Messages are kept in memory for the current app session;
real messaging between phones, accounts, and calls need a backend and are not
included in this demo.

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

Deploy the included rules with:

```powershell
firebase deploy --only firestore:rules
```

## Invite family by SMS

Tap the invite button to open the phone's SMS app with a link to the latest
Android APK release. Choose recipients and send the message. APK releases are
published by tagging a commit with a `v*` version.
