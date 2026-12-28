# IT Daily Tasks - Multi-Campus Android Asset Register
## Step 3: Build & Deploy Guide

### 1. Prerequisites

- Flutter SDK (latest stable version)
- Android Studio with Android SDK
- Free cloud account (Firebase or Supabase)

### 2. Free Cloud Backend Setup (Firebase Spark Tier)

#### A. Create Firebase Project
1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Click "Add project" and name it (e.g., "it-daily-tasks-<your-name>")
3. Disable Google Analytics (not required for this app)
4. Wait for project provisioning

#### B. Enable Firebase Services
1. **Authentication**: Go to Build > Authentication > Get started > Enable Email/Password sign-in
2. **Firestore Database**: Go to Build > Firestore Database > Create database > Start in test mode (we'll secure rules later)
3. **Storage** (optional): For asset images if needed

#### C. Configure Web API Keys
1. Go to Project Settings > General > Your apps > Web app (+)
2. Register app nickname as "it_daily_tasks_web"
3. Copy the Firebase config (apiKey, authDomain, projectId, storageBucket, messagingSenderId, appId)

#### D. Set Up Environment Variables
Create a `.env` file in the project root (or use GitHub Secrets):

```env
FIREBASE_API_KEY=your_api_key_from_firebase
FIREBASE_AUTH_DOMAIN=your_project_id.firebaseapp.com
FIREBASE_PROJECT_ID=your_project_id
FIREBASE_STORAGE_BUCKET=your_project_id.appspot.com
FIREBASE_MESSAGING_SENDER_ID=your_sender_id
FIREBASE_APP_ID=your_app_id
```

#### E. Update Firebase Config
In `lib/core/providers.dart`, the `webFirebaseOptions()` function already reads from environment variables. The app uses:
- `webFirebaseOptions()` for web deployment
- Default Firebase options for Android (auto-config from `google-services.json`)

#### F. Secure Firestore Rules
Go to Firebase Console > Firestore Database > Rules and update:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function signedIn() {
      return request.auth != null;
    }
    
    function userDoc() {
      return get(/databases/$(database)/documents/users/$(request.auth.uid));
    }
    
    function isActive() {
      return signedIn() && 
        exists(/databases/$(database)/documents/users/$(request.auth.uid)) && 
        userDoc().data.active == true;
    }
    
    function isDeveloper() {
      return isActive() && userDoc().data.role == 'developer';
    }
    
    function isSuperAdmin() {
      return isActive() && userDoc().data.role == 'super_admin';
    }
    
    function isOrganizationAdmin() {
      return isActive() && userDoc().data.role == 'admin';
    }
    
    function isCampusITStaff() {
      return isActive() && userDoc().data.role == 'campus_it_staff';
    }
    
    function isReadOnlyAuditor() {
      return isActive() && userDoc().data.role == 'read_only_auditor';
    }
    
    function canManageOrganizations() {
      return isSuperAdmin() || isDeveloper();
    }
    
    function canManageCampuses() {
      return isSuperAdmin() || 
             isDeveloper() || 
             isOrganizationAdmin() || 
             isCampusITStaff();
    }
    
    function canManageAssets() {
      return isSuperAdmin() || 
             isDeveloper() || 
             isOrganizationAdmin() || 
             isCampusITStaff();
    }
    
    function canCheckInOut() {
      return isSuperAdmin() || 
             isDeveloper() || 
             isOrganizationAdmin() || 
             isCampusITStaff();
    }
    
    function canViewAnalytics() {
      return true; // Everyone can view, but only non-auditors can modify
    }
    
    // Users collection
    match /users/{uid} {
      allow read: if isSuperAdmin() || 
                  (signedIn() && request.auth.uid == uid) ||
                  userDoc().data.role == 'campus_lead' && resource.data.campusId == userDoc().data.campusId;
      allow create: if isSuperAdmin() || isDeveloper();
      allow update: if isSuperAdmin() || 
                    (signedIn() && request.auth.uid == uid && 
                     request.resource.data.diff(resource.data).affectedKeys().hasOnly(['phone'])) ||
                    isCampusITStaff();
      allow delete: if isSuperAdmin() || isDeveloper();
    }
    
    // Organizations collection
    match /organizations/{orgId} {
      allow read: if canViewAnalytics();
      allow create, update, delete: if canManageOrganizations();
    }
    
    // Campuses collection
    match /campuses/{campusId} {
      allow read: if isActive();
      allow create, update, delete: if canManageCampuses();
    }
    
    // Assets collection
    match /assets/{assetId} {
      allow read: if isActive();
      allow create: if isSuperAdmin() || isDeveloper() || isOrganizationAdmin();
      allow update: if isSuperAdmin() || isDeveloper() || 
                    (isCampusITStaff() && resource.data.campusId == userDoc().data.campusId) ||
                    (signedIn() && request.auth.uid == uid);
      allow delete: if isSuperAdmin() || isDeveloper();
    }
    
    // ... similar rules for categories, models, licenses, accessories, check-in/out history, maintenance records
  }
}
```

#### G. Download google-services.json
1. Go to Project Settings > Android app
2. Download `google-services.json`
3. Place it at `/home/orbalia/Music/FIS-IT/android/app/google-services.json`

### 3. Building and Signing the Android APK

#### A. Build Debug APK
```bash
cd /home/orbalia/Music/FIS-IT
flutter build apk --debug
# Output: build/app/outputs/flutter-apk/app-debug.apk
```

#### B. Build Release APK (Signed)
1. **Create keystore** (one-time):
```bash
keytool -genkeypair -v -keystore it_daily_tasks.keystore -alias it_daily_tasks_key -keyalg RSA -keysize 2048 -validity 10950 -dname "cn=Adugna Gizaw, ou=IT Daily Tasks, c=ET"
```

2. **Build signed APK**:
```bash
flutter build apk --release --dart-define=FLUTTER_BASE_HREF=/ \
  --dart-define=FIREBASE_API_KEY=$FIREBASE_API_KEY \
  --dart-define=FIREBASE_AUTH_DOMAIN=$FIREBASE_AUTH_DOMAIN \
  --dart-define=FIREBASE_PROJECT_ID=$FIREBASE_PROJECT_ID \
  --dart-define=FIREBASE_STORAGE_BUCKET=$FIREBASE_STORAGE_BUCKET \
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=$FIREBASE_MESSAGING_SENDER_ID \
  --dart-define=FIREBASE_APP_ID=$FIREBASE_APP_ID
# Output: build/app/outputs/flutter-apk/app-release.apk
```

#### C. Distribute the APK
- **GitHub Releases**: Upload the `.apk` to a GitHub repository release
- **Firebase App Distribution**: 
  ```bash
  firebase appdistribution:distribute build/app/outputs/flutter-apk/app-release.apk \
    --app=your_firebase_app_id \
    --testers=tester1@example.com,tester2@example.com
  ```
- **Direct sharing**: Share the `.apk` file via email, USB, or internal network

### 4. Onboarding IT Team Members Across Campuses

#### A. Initial Setup
1. **Create super admin account**:
   - Run the app and sign up with a new email
   - Set role to `super_admin` via Firebase Console or direct Firestore write
   
2. **Configure organization profile**:
   - As super admin, use the app to create/organization profile
   - Set organization name, asset tag prefix (e.g., `FIS-CMP`), currency (ETB or USD)

3. **Create campuses**:
   - Navigate to Campus Manager
   - Add all campuses/branches/sites: `Main Campus`, `Branch A`, `East Campus`, etc.
   - Add building and floor structure for each campus

#### B. Assign Roles and Permissions
1. **Super Admin** (you): Full access to all features, organizations, campuses, users
2. **Organization Admin**: Can manage organization profile, all campuses, all assets
3. **Campus IT Staff**: Can manage their assigned campus, assets, check-in/out operations
4. **Read-Only Auditor**: Can view assets and reports but cannot modify data

To assign roles, directly update the user document in Firestore:
```javascript
db.collection('users').doc(uid).update({
  role: 'campus_it_staff',
  campusId: 'main-campus-id',
  active: true
});
```

#### C. CSV/JSON Import/Export

**Export current data**:
1. In the app, navigate to Settings > Export Data
2. Choose format: CSV or JSON
3. Download the file

**Import data**:
1. Prepare data in the compatible format (see below)
2. Navigate to Settings > Import Data
3. Select the file and map fields
4. Review and confirm imports

**Compatible CSV format** (matches existing HTML data structure):
```
id,name,email,role,campusId,phone,active
u1,John Doe,john@example.com,technician,campus1,+251912345678,true
u2,Jane Smith,jane@example.com,admin,campus1,+251912345679,true

Asset Tag Format: ORG-CMP-0001 (auto-generated from organization prefix + sequence)
```

### 5. Offline Caching & Sync Configuration

The app uses Firebase Firestore with persistence enabled by default:

```dart
FirebaseFirestore.instance.settings = const Settings(
  persistenceEnabled: true,
);
```

**Offline behavior**:
- **On first launch**: App loads data from local cache if online was previously used
- **On flaky connections**: UI shows stale data with "offline" indicator; actions are queued
- **When connection restores**: Automatic sync occurs within ~30 seconds
- **Queue storage**: Pending operations are stored locally and sent when online

**Testing offline mode**:
1. Enable airplane mode
2. Open the app - data should be from cache
3. Make changes - they'll be queued
4. Disable airplane mode - changes auto-sync

### 6. Troubleshooting

| Issue | Solution |
|-------|----------|
| App shows "Could not connect to Firestore" | Check internet connection; ensure Firebase project is active; verify google-services.json |
| Authentication fails | Enable Email/Password in Firebase Console > Authentication |
| Permission denied errors | Update Firestore rules; ensure user document exists in `users` collection |
| Assets not syncing across campuses | Verify campusId assignments; check user role permissions |
| APK won't install on device | Enable "Install unknown apps" in device settings; verify Android version compatibility |
| Offline mode not working | Ensure `persistenceEnabled: true` is set in main.dart; check Firestore console quotas |

### 7. Quick Test Checklist

- [ ] Flutter project opens without errors (`flutter pub get`)
- [ ] `flutter analyze` passes with no issues
- [ ] Debug APK builds successfully (`flutter build apk --debug`)
- [ ] Firebase project configured with Email/PAuth and Firestore
- [ ] google-services.json placed in `android/app/`
- [ ] Firestore rules deployed with proper role-based access
- [ ] About screen displays developer credentials correctly
- [ ] Role-based access control works (test with different roles)
- [ ] Asset can be created, checked in/out, and transferred between campuses
- [ ] CSV export/import maintains data compatibility
- [ ] Offline mode works (test with airplane mode)
