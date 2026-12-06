# Complete Deployment Guide — NovelCraft (Android Play Store, APK, Windows & macOS)

This single guide covers **everything** from turning this ZIP into an installable APK on your phone, enabling **Google Sign-In + Personal Google Drive Backup**, and publishing to the **Google Play Store** (plus Windows & macOS builds).

---

## Part 1: Build Your App in the Cloud From Your Phone (No PC Needed)

1. Open [github.com](https://github.com) in Chrome on your phone (enable **Desktop site** in Chrome's `⋮` menu).
2. Tap **`+` → New repository**, name it `novelcraft`, check **Add a README file**, and tap **Create repository**.
3. Tap the green **`<> Code`** button → **Codespaces** → **Create codespace on main**.
4. Upload `novelcraft_flutter_app.zip` into the Codespace file explorer, open the bottom terminal, and run:
   ```bash
   unzip novelcraft_flutter_app.zip && cp -r novelcraft_app/. . && rm -rf novelcraft_app novelcraft_flutter_app.zip
   git add . && git commit -m "Initial NovelCraft v2" && git push
   ```
5. Go to your GitHub repo's **Actions** tab. In ~6 minutes you will have downloadable builds under **Artifacts**:
   - `NovelCraft-Android-APK` (`app-release.apk` — unzip and tap to install on your phone!)
   - `NovelCraft-PlayStore-AAB` (`app-release.aab` — for Google Play Console)
   - `NovelCraft-Windows-App` (`novelcraft.exe` folder)
   - `NovelCraft-macOS-App` (`novelcraft.app`)

---

## Part 2: Enable Google Sign-In & Personal Google Drive Backup (Free, $0 Server Cost)

NovelCraft backs up each writer's novels inside a private hidden folder (`appDataFolder`) in **their own Google Drive** — you never have to run a server or pay for cloud storage.

1. Open [console.cloud.google.com](https://console.cloud.google.com) in Chrome (Desktop mode) and create a free project named **NovelCraft**.
2. Go to **APIs & Services → Library**, search for **Google Drive API**, and click **Enable**.
3. Go to **APIs & Services → OAuth consent screen**:
   - Choose **External**, fill in App Name (`NovelCraft`) and your support email.
   - Under **Scopes**, add `https://www.googleapis.com/auth/drive.appdata`.
   - Save and continue.
4. Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**:
   - Choose **Android**.
   - Enter your exact package name (e.g. `com.yourname.novelcraft` — matching `--org` in your build).
   - Paste your **SHA-1 certificate fingerprint** (from your release keystore below, and later also add the **Play App Signing SHA-1** from Google Play Console → Setup → App signing).
   - Tap **Create** (no secret key needs to be pasted into Dart for Android!).

---

## Part 3: Sign & Publish to Google Play Store

1. **Create a Release Signing Key (once)** inside your GitHub Codespace terminal:
   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   keytool -list -v -keystore upload-keystore.jks -alias upload
   ```
   - Copy the **SHA-1** fingerprint for Part 2 above.
   - Download `upload-keystore.jks` and back it up safely in Google Drive (never lose it!).
2. **Verify Target SDK = 36**: Per Google Play's policy, new apps submitted after August 31, 2026 must target **Android 16 (API level 36)** (`targetSdk = 36` in `android/app/build.gradle.kts`).
3. **Register on Google Play Console**: Go to [play.google.com/console](https://play.google.com/console) ($25 one-time fee + ID verification), tap **Create app**, upload your 512×512 icon, 1024×500 feature graphic, phone screenshots, and a simple Privacy Policy URL (explaining that novels are stored locally and optionally backed up only to the user's own Google Drive).
4. **Complete Closed Testing (New Personal Accounts)**:
   - Upload your signed `app-release.aab` under **Testing → Closed testing**.
   - Invite **15–20 testers** (friends/writers) so at least **12 testers remain opted in continuously for 14 days**.
5. **Go Live**: After 14 continuous days, tap **Apply for production** on your Play Console Dashboard, answer the brief testing questions, and promote your release to **Production**!
