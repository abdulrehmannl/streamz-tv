# Streamz TV

A cross-platform IPTV application built with Flutter & Kotlin, optimized for stability on Android TV.

## Overview
Streamz TV provides a seamless IPTV streaming experience with robust playback and an intuitive user interface. It is designed to be highly memory-efficient, ensuring smooth operation even on low-end hardware (like 1GB RAM Android TV sticks).

## Tech Stack
- **Framework:** Flutter SDK (`stable`)
- **Language:** Dart & Kotlin
- **Video Player:** ExoPlayer (via `media3`) handled through custom Kotlin bindings for flawless playback
- **State Management:** GetX
- **Remote Config:** Firebase Remote Config (Server URLs, EPG URLs)

## Getting Started

### Prerequisites
- Flutter SDK (`>=3.10.7`)
- Android Studio or VS Code
- A valid `google-services.json` file linked to your Firebase project.

### Setup Instructions
1. **Clone the repository:**
   ```bash
   git clone <repository_url>
   cd streamz_tv
   ```
2. **Install Dependencies:**
   ```bash
   flutter pub get
   ```
3. **Firebase Setup:**
   - Drop your `google-services.json` into `android/app/`.
   - Ensure the server values are correctly configured in your Firebase Remote Config panel inside your Firebase Console (`servers` and `epg_url` strings).
4. **Android Build (Release):**
   - For a production release, you must configure a keystore.
   - Set the variables in `android/local.properties`:
     ```properties
     KEY_ALIAS=YOUR_ALIAS
     KEY_PASS=YOUR_KEY_PASSWORD
     KEYSTORE_PATH=YOUR_KEYSTORE_PATH
     KEYSTORE_PASS=YOUR_STORE_PASSWORD
     ```
   - Build the APK: 
     ```bash
     flutter build apk --release
     ```

## License
All Rights Reserved. Do not distribute without explicit authorization.
