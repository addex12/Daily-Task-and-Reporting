<div align="center">

# 📋 IT Daily Tasks ( `Flutter` )

---

### **Offline-First Multi-Campus IT Task Management & Daily Reporting System**

*Assign, track, and report daily IT department tasks across campuses with real-time sync, analytics dashboards, and PDF/CSV exports — built for Android & Web.*

*በተለያዩ ካምፓሶች የሚሰጡ የአይቲ ዕለታዊ ተግባራትን እና ሪፖርቶችን ከኦፍላይን ድጋፍ ጋር በቀላሉ ይመዝግቡ፣ ይከታተሉ እና ሪፖርት ያድርጉ።*

**[Overview](#overview)** • **[Key Features](#-key-features)** • **[Tech Stack](#stack)** • **[Project Structure](#project-structure)** • **[Setup & Deployment](#setup--deployment)** • **[Testing Checklist](#testing-checklist)** • **[Contributing](CONTRIBUTING.md)**

<p>
  <a href="issues/new?template=bug_report.md">Report Bug</a> •
  <a href="issues/new?template=feature_request.md">Request Feature</a> •
  <a href="issues">Issues</a> •
  <a href="CONTRIBUTING.md">Contributing</a> •
  <a href="DEPLOYMENT_GUIDE.md">Deployment Guide</a>
</p>

</div>

---

## ✨ Key Features

- **Multi-Campus IT Task Assignment** — Assign, track, update, and close daily IT support and operations tasks across campuses with role-based access control.
- **Offline-First Real-Time Sync** — Built on **Cloud Firestore** with offline persistence so field technicians can log updates even with spotty connectivity.
- **Automated Daily Reporting & Exports** — Generate shareable **PDF** and **CSV** task reports for management reviews and audits.
- **Interactive Analytics Dashboard** — Visualize team productivity, pending vs. completed tasks, and campus workload trends with `fl_chart`.
- **Cross-Platform Deployment** — Ship a signed **Android APK** and deploy the **Flutter Web** app on **Firebase Hosting** from a single codebase.

## 🔎 Search & Discovery Keywords

<details>
<summary><b>Click to expand project keywords & use cases</b></summary>

`flutter task management app` · `firebase daily reporting app` · `it department task tracker` · `campus helpdesk flutter` · `riverpod firebase starter` · `cloud firestore offline persistence` · `flutter pdf csv export` · `flutter material 3 dashboard` · `fl_chart analytics dashboard` · `employee daily work report app` · `open source task assignment` · `flutter web firebase hosting` · `android it support ticketing` · `dart riverpod firestore crud`

</details>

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
