<div align="center">

# Daily Tasks

**Cross-platform Flutter & Firebase app for assigning, tracking, and reporting IT department daily tasks across campuses.**

<p>
  <a href="#overview">Overview</a> •
  <a href="#stack">Stack</a> •
  <a href="#project-structure">Project Structure</a> •
  <a href="#setup--deployment">Setup &amp; Deployment</a> •
  <a href="#testing-checklist">Testing Checklist</a> •
  <a href="#contributing-security--license">Contributing &amp; License</a>
</p>

</div>

---

## Overview

Flutter app for assigning and reporting IT department tasks across campuses.

## Stack

- Flutter stable and Material 3
- Riverpod
- Firebase Authentication
- Cloud Firestore with offline persistence
- Firebase Hosting
- Firebase Storage (optional)
- `fl_chart`, PDF, CSV and share plugins

## Project Structure

<details>
<summary><b>📁 View Project Structure</b></summary>

```text
lib/
  core/
    models.dart
    providers.dart
    theme.dart
  features/
    auth/
    tasks/
    reports/
    dashboard/
    profile/
    app_shell.dart
  main.dart
test/
scripts/seed_admin.js
firestore.rules
firebase.json
```

</details>

## Setup & Deployment

<details>
<summary><b>🔥 Setup &amp; Firebase Configuration (including creating the first admin / seed_admin.js)</b></summary>

### Firebase setup

1. Create a Firebase project and keep it on the **Spark** plan.
2. Add an Android app with package name `com.elegance`.
3. Download `google-services.json` and place it at `android/app/google-services.json`.
4. Enable **Authentication > Sign-in method > Email/password**.
5. Create a Cloud Firestore database in production mode.
6. Deploy rules:
   ```bash
   firebase login
   firebase use --add
   firebase deploy --only firestore:rules
   ```
7. Optional: enable Firebase Storage. Add Storage rules before storing photos.

Firestore offline persistence is enabled in [lib/main.dart](lib/main.dart).

### Create the first admin

Use a Firebase service account only on a trusted admin machine. Never place it
inside the app or commit it to source control.

```bash
cd scripts
npm init -y
npm install firebase-admin
export GOOGLE_APPLICATION_CREDENTIALS="/absolute/path/service-account.json"
export FIREBASE_PROJECT_ID="your-project-id"
node seed_admin.js admin@example.com "StrongPassword123!" "IT Manager"
```

The script creates Firebase Auth and `users/{uid}` with role `admin`.
Additional users are created from the in-app dashboard using a secondary
Firebase app, so the signed-in administrator is not changed.

</details>

<details>
<summary><b>🚀 Build &amp; Deployment (Android APK &amp; Firebase Hosting)</b></summary>

> See also the full [Deployment Guide](DEPLOYMENT_GUIDE.md).

### Signed Android APK

Create a keystore outside source control:

```bash
keytool -genkey -v \
  -keystore "$HOME/it-daily-tasks.jks" \
  -storetype JKS \
  -keyalg RSA -keysize 2048 -validity 10000 \
  -alias it_daily_tasks
```

Create `android/key.properties`:

```properties
storePassword=YOUR_STORE_PASSWORD
keyPassword=YOUR_KEY_PASSWORD
keyAlias=it_daily_tasks
storeFile=/absolute/path/to/it-daily-tasks.jks
```

The Gradle release configuration reads this file and signs the release APK.
Never commit `android/key.properties`.

Build:

```bash
flutter clean
flutter pub get
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`

### Firebase Hosting / web

Build using Web app values from Firebase Console:

```bash
flutter build web --release \
  --dart-define=FIREBASE_API_KEY="..." \
  --dart-define=FIREBASE_AUTH_DOMAIN="project.web.app" \
  --dart-define=FIREBASE_PROJECT_ID="project-id" \
  --dart-define=FIREBASE_STORAGE_BUCKET="project.appspot.com" \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID="..." \
  --dart-define=FIREBASE_APP_ID="..."

firebase deploy --only hosting
```

The free Hosting URL is normally `https://<project-id>.web.app`.

</details>

## Testing Checklist

<details>
<summary><b>✅ Testing Checklist</b></summary>

- Seeded admin can sign in.
- Technician and admin profiles load after login.
- Technician cannot see another user's tasks or reports.
- Admin creates users and campuses.
- Admin assigns tasks.
- Technician updates task status and blocked reason.
- Technician submits one report per day.
- Report CSV/PDF export shares successfully.
- Offline task/report writes synchronize after reconnecting.
- Light/dark/system themes work.
- Signed APK installs and opens on a low-end Android device.

</details>

## Contributing, Security & License

- [Contributing Guide](CONTRIBUTING.md)
- [Code of Conduct](CODE_OF_CONDUCT.md)
- [Security Policy](SECURITY.md)
- [License](LICENSE)
