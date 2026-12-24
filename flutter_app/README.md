# Ludriva (Ludo 8) Flutter App

This Flutter app wraps `https://ludo-party-11f0.onrender.com` in a full-screen dark WebView so all 2–8 player boards, Socket.IO multiplayer, AI bots, Firebase login, and Adsterra ads work out of the box.

## Build & Run

1. Open PowerShell in this folder and generate the Android/iOS runner files (safe to run even with `lib/main.dart` and `pubspec.yaml` already present):
   ```powershell
   cd e:\Own\Ludo\flutter_app
   flutter create . --project-name ludriva_ludo --org com.ludriva.ludo8
   flutter pub get
   ```

2. Ensure Android has internet permission in `android/app/src/main/AndroidManifest.xml` (inside `<manifest>`):
   ```xml
   <uses-permission android:name="android.permission.INTERNET" />
   ```

3. Run on a connected phone/emulator or build a release APK:
   ```powershell
   flutter run
   # or build APK:
   flutter build apk --release
   ```
   The APK will be at `build/app/outputs/flutter-apk/app-release.apk`.
