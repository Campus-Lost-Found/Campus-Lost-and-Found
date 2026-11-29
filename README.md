# Campus Lost and Found

Flutter cross-platform app (Android/iOS, with a web build) for reporting, browsing, and managing campus lost and found items. **Status:** working local-first demo — Firebase code exists, but config files are missing, so it runs on `shared_preferences`.

## What's implemented

- Lost/found reports with photos (`image_picker`), details, owner-only edit/close, and audit records
- Browse, search, category/date filter; claims, claim tracking, and claim notifications
- Roles: Student (report/claim), Staff (review), Admin (dashboard + role management)
- Login/register, session restore, profile/password editing, seeded demo reports
- Shared theme/widgets (`app_style.dart`) and 12 named routes (`main.dart`)

## Project layout

```text
lost_and_found_app/                 # Flutter project; run commands here
├── lib/main.dart, app_style.dart, local_store.dart, user_access.dart
├── lib/lost_report.dart, claim_report.dart, found_report.dart, upload_pic.dart
├── lib/search_page.dart, track_claim.dart, report_detail_page.dart,
│   manage_report.dart, profile_page.dart, admin_dashboard.dart
├── lib/firebase/auth_service.dart, firebase_bootstrap.dart,
│   firestore_storage_backend.dart
└── test/widget_test.dart           # auth, roles, CRUD, search/filter, profile, access
```

## Run and test

```bash
cd lost_and_found_app
flutter pub get
flutter analyze
flutter test
flutter run                         # or: flutter run -d chrome
```

Real phone: enable USB debugging, `flutter devices`, then `flutter run -d <id>`. Chrome device toolbar (F12 → Ctrl+Shift+M) checks layout only, not camera/storage behavior.

## Accounts and data

- `admin@cadt.edu.kh` (Admin) and `staff.one@gmail.com` (Staff) are predefined in `lib/firebase/auth_service.dart` **without passwords** — set one via **Create an account**.
- Data is local to each device/browser, not shared or server-secured.
- To go live: add `lib/firebase/firebase_options.dart`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, `firebase.json`; enable Auth/Firestore/Storage; pass options in `firebase_bootstrap.dart`.

## Known issues

BUG-01 edited report leaves Browse; BUG-02 date filter cannot be reset; BUG-03 cancel Edit hides found item; BUG-04 local data lost after restart (Chrome profile suspected); BUG-05 no default admin password; BUG-06 camera/gallery needs real-device testing.

## Next steps

Split large files into models/repositories/UI, reuse widgets, finish Firebase Auth/Firestore/Storage, improve upload validation, filters, notifications and profile, and retest after each change.

**Doc note:** the auth service is at `lib/firebase/auth_service.dart`, not `lib/auth_service.dart`.
