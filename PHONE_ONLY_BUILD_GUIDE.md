# Phone-Only Build & Publish Guide (No PC or Mac Needed)

You can compile **NovelCraft** into an Android `.apk`, Play Store `.aab`, Windows `.exe`, and macOS `.app` using only your phone's web browser via **GitHub Actions** (free for public repos, with free monthly minutes for private repos).

---

## Step 1: Upload the Project to GitHub (From Your Phone)

1. Open [github.com](https://github.com) in Chrome on your phone (switch to **Desktop site** in Chrome's `⋮` menu if buttons are hidden) and sign in or create a free account.
2. Tap **`+` → New repository**, name it `novelcraft`, and tap **Create repository**.
3. Tap **uploading an existing file** (or open **GitHub Codespaces** from the green `<> Code` button → **Codespaces** → **Create codespace on main**, which lets you drag-and-drop or unzip `novelcraft_flutter_app.zip` right in your browser).
4. Make sure the files inside `novelcraft_app/` (including `pubspec.yaml`, `lib/`, `test/`, and `.github/workflows/build_release.yml`) sit at the root of your repository, then commit to `main`.

---

## Step 2: Download Your Ready-to-Install Android APK, Windows & macOS Builds

1. In your GitHub repo, tap the **Actions** tab at the top.
2. You'll see **Build NovelCraft (Android APK/AAB, Windows, macOS)** running automatically (takes ~5–8 minutes).
   - You can also tap **Run workflow** manually anytime and enter your own unique App ID (like `com.yourname.novelcraft`).
3. Once it shows a green checkmark, scroll down to **Artifacts** and tap:
   - **`NovelCraft-Android-APK`** → downloads a ZIP containing `app-release.apk`. Unzip it on your phone and tap `app-release.apk` to install NovelCraft directly on your phone!
   - **`NovelCraft-PlayStore-AAB`** → contains `app-release.aab` for Google Play.
   - **`NovelCraft-Windows-App`** & **`NovelCraft-macOS-App`** → ready-to-share desktop builds.

---

## Step 3: Sign Your `.aab` & Publish to Google Play (Still From Your Phone)

1. For Play Store uploads, you need a **release signing key** (the default workflow builds an unsigned/debug-signed bundle for instant testing).
2. Inside **GitHub Codespaces** on your phone browser, open the built-in terminal and run:
   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Download `upload-keystore.jks` to your phone and back it up to Google Drive (never lose it!).
3. Add your signing config to `android/app/build.gradle.kts` (and verify `targetSdk = 36` for Android 16), then run `flutter build appbundle --release` right inside Codespaces or via GitHub Secrets in Actions.
4. Open [play.google.com/console](https://play.google.com/console) in your phone browser (Desktop mode), create your app, upload `app-release.aab` to **Closed testing**, invite 15–20 testers for 14 continuous days, and then apply for **Production**.
