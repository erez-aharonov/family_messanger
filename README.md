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
