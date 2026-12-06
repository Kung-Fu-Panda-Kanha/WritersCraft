# NovelCraft — Cross-Platform Native Novel & Sub-Page Manager

**NovelCraft** is a standalone native application built with **Flutter (Dart)** that compiles directly to:
- **Android** (`.apk` for direct install and `.aab` for Google Play Store)
- **Windows** (native desktop `.exe`)
- **macOS** (native desktop `.app`)

It is **not a web app** and does **not** touch your phone's built-in notes app. All novels and formatting are stored privately on-device in local JSON storage (`NovelCraft/novelcraft_library.json`), with one-click Markdown export.

---

## Features

1. **5-Level Novel Hierarchy**
   - **Novel** → **Arc** → **Sub-Arc** → **Chapter** → **Unit** (scenes / beats / notes)
   - Collapsible animated outline tree, breadcrumb navigation, instant search across all levels, reorder up/down, rename, and delete.
2. **Multi-Script Rich Text Editor**
   - **Formatting**: Bold (`Ctrl/Cmd+B`), Italic (`Ctrl/Cmd+I`), Underline (`Ctrl/Cmd+U`), Strikethrough, Headings (`H1`/`H2`/`H3`), Highlight colors, Clear Formatting, and Undo/Redo (`Ctrl/Cmd+Z`, `Ctrl/Cmd+Y`).
   - **All Scripts Supported**: Built on Flutter's native HarfBuzz/Impeller text engine with cross-platform Noto font fallbacks for Latin, Devanagari (Hindi/Sanskrit/Marathi), Odia, Bengali, Tamil, Telugu, Arabic/Urdu/Hebrew (with **Auto / LTR / RTL** direction toggle), Cyrillic, and CJK (Japanese/Korean/Chinese).
   - **Unicode-Aware Word Count**: Accurately counts words across both space-delimited scripts and CJK scripts.
3. **Smooth Adaptive Interface**
   - **Desktop (Windows & macOS)**: 3-pane collapsible workspace (Outline Tree · Distraction-Free Editor · Unit Inspector) + Focus Mode.
   - **Mobile (Android)**: Slide-out Hierarchy Drawer, touch-friendly horizontal formatting bar, and bottom-sheet Unit Inspector.
   - **Themes**: Paper Light, Warm Sepia, and Midnight Dark.

---

## Quick Start (First-Time Setup)

### 1. Install Prerequisites
- Install the [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.19 or newer).
- Run `flutter doctor` in your terminal to confirm your target platforms are ready:
  - **For Android**: Android Studio + Android SDK
  - **For Windows**: Visual Studio (Desktop development with C++)
  - **For macOS**: Xcode + CocoaPods (must be built on a Mac)

### 2. Generate Native Platform Runners & Install Dependencies
Unzip this folder, open a terminal inside `novelcraft_app/`, and run:

```bash
flutter create . --platforms=android,windows,macos --org com.yourname.novelcraft
flutter pub get
flutter test
```

> **Why `flutter create .`?** It generates the exact Android Gradle, Windows CMake, and macOS Xcode wrapper files matching your installed Flutter SDK version without altering `lib/`, `test/`, or `pubspec.yaml`.

### 3. Run Locally
```bash
# Android emulator or connected USB phone
flutter run -d android

# Windows native app
flutter run -d windows

# macOS native app
flutter run -d macos
```

---

## Building Installers & Publishing to Google Play Store

### Android APK (Direct Install / Sharing)
```bash
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`

### Android App Bundle (Google Play Store)
1. Generate a signing keystore (one-time):
   ```bash
   keytool -genkey -v -keystore upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
2. Create `android/key.properties`:
   ```properties
   storePassword=YOUR_STORE_PASSWORD
   keyPassword=YOUR_KEY_PASSWORD
   keyAlias=upload
   storeFile=../upload-keystore.jks
   ```
3. Configure signing in `android/app/build.gradle.kts` (or `build.gradle`) per the [official Flutter Android deployment guide](https://docs.flutter.dev/deployment/android).
4. Build the Play Store bundle:
   ```bash
   flutter build appbundle --release
   ```
   Output: `build/app/outputs/bundle/release/app-release.aab` — upload this file in **Google Play Console**.

### Windows Native Build
```bash
flutter build windows --release
```
Output: `build/windows/x64/runner/Release/novelcraft.exe` (distribute the entire `Release/` folder or package it with Inno Setup / MSIX).

### macOS Native Build (run on macOS)
```bash
flutter build macos --release
```
Output: `build/macos/Build/Products/Release/novelcraft.app`

---

## Project Structure

```text
novelcraft_app/
├── pubspec.yaml
├── analysis_options.yaml
├── README.md
├── lib/
│   ├── main.dart                       # App entry point & lifecycle auto-save
│   ├── models/novel_models.dart        # Novel > Arc > Sub-Arc > Chapter > Unit models
│   ├── services/storage_service.dart   # Local JSON persistence & Markdown export
│   ├── state/app_state.dart            # Hierarchy CRUD, search, and debounced saving
│   ├── theme/app_theme.dart            # Paper, Sepia, Midnight themes + script fallbacks
│   ├── editor/
│   │   ├── rich_text_controller.dart   # Multi-script rich text engine + Undo/Redo
│   │   └── formatting_toolbar.dart     # Bold/Italic/Underline/Headings/RTL toolbar
│   ├── widgets/
│   │   ├── hierarchy_sidebar.dart      # Animated collapsible Arc > Unit tree
│   │   ├── inspector_panel.dart        # POV, setting, notes, chapter goal, export
│   │   └── unit_editor_view.dart       # Editor canvas, breadcrumbs, keyboard shortcuts
│   └── screens/
│       ├── library_screen.dart         # Multi-novel bookshelf & creator dialog
│       └── workspace_screen.dart       # Adaptive desktop/mobile workspace
└── test/
    └── novel_models_test.dart          # Serialization & multi-script unit tests
```
