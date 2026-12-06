# First-Time Step-by-Step Publishing Guide (Android Play Store, APK, Windows & macOS)

If this is your very first time building and publishing an app, follow these steps in order.

---

## Step 1: Install the Free Tools on Your Computer

1. **Install Flutter SDK**: Download and install from [docs.flutter.dev/get-started/install](https://docs.flutter.dev/get-started/install).
2. **Install Android Studio** (for Android APK & Play Store): Download from [developer.android.com/studio](https://developer.android.com/studio). During setup, let it install the **Android SDK** and **Android SDK Command-line Tools**.
3. **For Windows Desktop builds** (only if on Windows): Install **Visual Studio Community** and check the **"Desktop development with C++"** workload.
4. **For macOS Desktop builds** (only if on a Mac): Install **Xcode** from the Mac App Store.
5. Open Terminal / Command Prompt and verify everything is green:
   ```bash
   flutter doctor
   ```

---

## Step 2: Initialize the Project & Test It Locally

1. Unzip `novelcraft_flutter_app.zip` and open Terminal inside the `novelcraft_app` folder.
2. Generate the native Android, Windows, and macOS project runners (replace `com.yourname.novelcraft` with your own unique reverse-domain package ID — you cannot change this after publishing to Google Play!):
   ```bash
   flutter create . --platforms=android,windows,macos --org com.yourname.novelcraft
   flutter pub get
   flutter test
   ```
3. Run the app on your computer or USB-connected Android phone to test it:
   ```bash
   flutter run
   ```

---

## Step 3: Build an Android APK (To Install Directly on Phones)

If you want a standalone `.apk` file to test on your Android phone or share with friends:
```bash
flutter build apk --release
```
Your APK will be created at:
`build/app/outputs/flutter-apk/app-release.apk`

---

## Step 4: Prepare for Google Play Store (First-Time Checklist)

Before uploading to the Play Store, complete these four setup items:

### 4.1 Create a Google Play Console Account
- Go to [play.google.com/console](https://play.google.com/console) and register a **Developer Account** (one-time $25 USD registration fee, plus identity verification).

### 4.2 Check Android Target API Level (Required by Google Play)
- Starting **August 31, 2026**, new apps submitted to Google Play must target **Android 16 (API level 36)** or higher ([Google Play Target API Policy](https://support.google.com/googleplay/android-developer/answer/11926878?hl=en)).
- Open `android/app/build.gradle.kts` (or `build.gradle`) and verify `compileSdk = 36` and `targetSdk = 36`.

### 4.3 Create Your Release Signing Key (Keep This File Safe Forever!)
Run this once inside `novelcraft_app/`:
```bash
keytool -genkey -v -keystore android/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```
Then create a file `android/key.properties`:
```properties
storePassword=YOUR_KEYSTORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=upload
storeFile=upload-keystore.jks
```
Follow the signing config snippet in the [official Flutter Android Deployment Guide](https://docs.flutter.dev/deployment/android) to hook `key.properties` into `android/app/build.gradle.kts`.

### 4.4 Build the Signed Play Store Bundle (`.aab`)
Google Play requires an **Android App Bundle (`.aab`)**, not an `.apk`:
```bash
flutter build appbundle --release
```
Your upload file will be at:
`build/app/outputs/bundle/release/app-release.aab`

---

## Step 5: Upload & Pass Google Play Closed Testing

1. In **Google Play Console**, click **Create app** → enter **NovelCraft**, select **App**, **Free** (or Paid), and complete the dashboard checklist:
   - **App icon** (512 × 512 px PNG)
   - **Feature graphic** (1024 × 500 px PNG)
   - **Screenshots** (at least 2 phone screenshots)
   - **Privacy Policy URL** (since NovelCraft stores data 100% offline on the device and collects no personal data, you can host a simple 1-page Privacy Policy on GitHub Pages or Google Sites stating that no user data is collected)
   - **Data Safety & Content Rating** questionnaires
2. **Important Rule for New Personal Accounts**: Personal Play Console accounts created after November 13, 2023 must run a **Closed Test** with at least **12 testers opted in continuously for 14 days** before applying for Production access ([Google Play Testing Requirements](https://support.google.com/googleplay/android-developer/answer/14151465?hl=en)).
   - Go to **Testing → Closed testing → Create track**, upload your `app-release.aab`, and invite 15–20 friends/writers (keeping a buffer above 12 so nobody dropping out resets your 14-day clock).
   - After 14 continuous days of active opt-in, click **Apply for production** on your Play Console Dashboard and answer the short testing feedback questions.
3. Once approved, promote your `.aab` release to the **Production** track — after Google's review, your app goes live on Google Play!

---

## Step 6: Build Native Windows & macOS Versions

- **Windows (`.exe`)** — run on a Windows PC:
  ```bash
  flutter build windows --release
  ```
  Find your standalone app folder at `build/windows/x64/runner/Release/` (zip that folder or wrap it with Inno Setup / MSIX to distribute or submit to Microsoft Store).

- **macOS (`.app`)** — run on a Mac:
  ```bash
  flutter build macos --release
  ```
  Find your app at `build/macos/Build/Products/Release/novelcraft.app` (you can distribute it as a `.dmg` or publish via Xcode to the Mac App Store with an Apple Developer account).
