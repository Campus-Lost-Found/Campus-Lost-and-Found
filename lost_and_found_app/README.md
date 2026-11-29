# lost_and_found_app

This is the Flutter app for the **Campus Lost and Found** project. Full documentation, setup steps, Firebase requirements, known issues, and technical debt are in the [repository README](../README.md).

Quick start from this directory:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Note: the authentication service lives in `lib/firebase/auth_service.dart` (not `lib/auth_service.dart`). Firebase configuration files are not included, so the app currently runs with local `shared_preferences` storage.
