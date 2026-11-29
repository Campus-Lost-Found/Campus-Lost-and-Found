import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../local_store.dart';

const Set<String> _preconfiguredAdminEmails = <String>{'admin@cadt.edu.kh'};
const Set<String> _preconfiguredStaffEmails = <String>{'staff.one@gmail.com'};

enum UserRole {
  student,
  staff,
  admin;

  String get label => switch (this) {
    UserRole.student => 'Student',
    UserRole.staff => 'Staff',
    UserRole.admin => 'Admin',
  };

  bool get canReview => this == UserRole.staff || this == UserRole.admin;
  bool get canManageRoles => this == UserRole.admin;
}

class UserRecord {
  final String id;
  final String name;
  final String email;
  final String passwordSalt;
  final String passwordHash;
  final bool hasCredential;
  final UserRole role;

  const UserRecord({
    required this.id,
    required this.name,
    required this.email,
    required this.passwordSalt,
    required this.passwordHash,
    required this.role,
    this.hasCredential = false,
  });

  factory UserRecord.fromJson(Map<String, dynamic> json) {
    final roleName = json['role'];
    final role = UserRole.values.where((value) => value.name == roleName);
    if (role.isEmpty) {
      throw StateError('A saved user has an invalid role.');
    }
    final salt = json['passwordSalt'] as String;
    final hash = json['passwordHash'] as String;
    return UserRecord(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      passwordSalt: salt,
      passwordHash: hash,
      hasCredential:
          json['hasCredential'] as bool? ?? (salt.isNotEmpty && hash.isNotEmpty),
      role: role.first,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'passwordSalt': passwordSalt,
    'passwordHash': passwordHash,
    'hasCredential': hasCredential,
    'role': role.name,
  };

  UserRecord withRole(UserRole newRole) => UserRecord(
    id: id,
    name: name,
    email: email,
    passwordSalt: passwordSalt,
    passwordHash: passwordHash,
    hasCredential: hasCredential,
    role: newRole,
  );

  UserRecord copyWith({
    String? name,
    String? email,
    String? passwordSalt,
    String? passwordHash,
    bool? hasCredential,
    UserRole? role,
  }) => UserRecord(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    passwordSalt: passwordSalt ?? this.passwordSalt,
    passwordHash: passwordHash ?? this.passwordHash,
    hasCredential: hasCredential ?? this.hasCredential,
    role: role ?? this.role,
  );
}

class AccessDeniedException implements Exception {
  const AccessDeniedException();

  @override
  String toString() => 'Access denied';
}

class AuthService {
  static const String _usersKey = 'campus_find_users';
  static const String _sessionKey = 'campus_find_session_user_id';
  static UserRecord? _currentUser;
  static bool _useFirebase = false;
  static StreamSubscription<User?>? _authSubscription;

  static UserRecord? get currentUser => _currentUser;
  static UserRole? get currentRole => _currentUser?.role;
  static bool get canReview => currentRole?.canReview ?? false;
  static bool get canManageRoles => currentRole?.canManageRoles ?? false;
  static bool get usingFirebase => _useFirebase;

  static bool isPreconfiguredStaffEmail(String email) =>
      _preconfiguredStaffEmails.contains(email.trim().toLowerCase());

  static bool isPreconfiguredAdminEmail(String email) =>
      _preconfiguredAdminEmails.contains(email.trim().toLowerCase());

  @visibleForTesting
  static void setCurrentUserForTesting(UserRecord? user) {
    _currentUser = user;
  }

  static void useFirebase() => _useFirebase = true;

  static void useLocal() {
    _useFirebase = false;
    _currentUser = null;
  }

  @visibleForTesting
  static void useLocalForTesting() => useLocal();

  static Future<List<UserRecord>> _users({bool provisionStaff = true}) async {
    final records = await LocalStore.readRecords(_usersKey);
    final users = records.map(UserRecord.fromJson).toList(growable: true);
    if (!provisionStaff) return users;

    var changed = false;
    for (final email in _preconfiguredAdminEmails) {
      if (users.any((user) => user.email == email)) continue;
      users.add(
        UserRecord(
          id: LocalStore.createId(),
          name: 'Preconfigured admin',
          email: email,
          passwordSalt: '',
          passwordHash: '',
          hasCredential: false,
          role: UserRole.admin,
        ),
      );
      changed = true;
    }
    for (final email in _preconfiguredStaffEmails) {
      if (users.any((user) => user.email == email)) continue;
      users.add(
        UserRecord(
          id: LocalStore.createId(),
          name: 'Preconfigured staff',
          email: email,
          passwordSalt: '',
          passwordHash: '',
          hasCredential: false,
          role: UserRole.staff,
        ),
      );
      changed = true;
    }
    if (changed) {
      await LocalStore.writeRecords(
        _usersKey,
        users.map((user) => user.toJson()).toList(),
      );
    }
    return users;
  }

  static Future<void> _writeUsers(List<UserRecord> users) =>
      LocalStore.writeRecords(
        _usersKey,
        users.map((record) => record.toJson()).toList(),
      );

  static Future<UserRecord> _ensurePreconfiguredAdmin(UserRecord user) async {
    if (!_preconfiguredAdminEmails.contains(user.email) ||
        user.role == UserRole.admin) {
      return user;
    }
    final users = await _users(provisionStaff: false);
    final index = users.indexWhere(
      (item) => item.id == user.id || item.email == user.email,
    );
    if (index < 0) return user;
    final promoted = users[index].withRole(UserRole.admin);
    users[index] = promoted;
    await _writeUsers(users);
    return promoted;
  }

  static Future<void> _bindFirebaseAuthState() async {
    await _authSubscription?.cancel();
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((
      firebaseUser,
    ) async {
      if (firebaseUser == null) {
        _currentUser = null;
        return;
      }
      final users = await _users(provisionStaff: false);
      for (final user in users) {
        if (user.id == firebaseUser.uid) {
          _currentUser = user;
          return;
        }
      }
    });
  }

  static Future<void> initialize() async {
    await _users();
    if (_useFirebase) await _bindFirebaseAuthState();
  }

  static Future<bool> hasUsers() async => (await _users()).isNotEmpty;

  static Future<bool> hasUsableAccounts() async {
    final users = await _users(provisionStaff: false);
    if (_useFirebase) return users.any((user) => user.hasCredential);
    return users.any(
      (user) => user.passwordSalt.isNotEmpty && user.passwordHash.isNotEmpty,
    );
  }

  static Future<void> deleteLocalAccount(String email) async {
    if (_useFirebase) {
      throw StateError('Delete Firebase accounts from the Firebase console.');
    }
    final normalizedEmail = email.trim().toLowerCase();
    final users = await _users(provisionStaff: false);
    final removed = users.where((user) => user.email == normalizedEmail);
    users.removeWhere((user) => user.email == normalizedEmail);
    await _writeUsers(users);
    final sessionUserId = await LocalStore.readString(_sessionKey);
    if (sessionUserId != null &&
        removed.any((user) => user.id == sessionUserId)) {
      await LocalStore.remove(_sessionKey);
    }
    if (_currentUser?.email == normalizedEmail) _currentUser = null;
  }

  static Future<bool> needsStaffPasswordSetup(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final expectedRole = _preconfiguredAdminEmails.contains(normalizedEmail)
        ? UserRole.admin
        : UserRole.staff;
    final users = await _users();
    if (_useFirebase) {
      return users.any(
        (user) =>
            user.email == normalizedEmail &&
            user.role == expectedRole &&
            !user.hasCredential,
      );
    }
    return users.any(
      (user) =>
          user.email == normalizedEmail &&
          user.role == expectedRole &&
          user.passwordSalt.isEmpty &&
          user.passwordHash.isEmpty,
    );
  }

  static Future<UserRecord?> restoreSession() async {
    if (_useFirebase) {
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser == null) {
        await LocalStore.remove(_sessionKey);
        return null;
      }
      final users = await _users(provisionStaff: false);
      for (final user in users) {
        if (user.id == firebaseUser.uid) {
          final promoted = await _ensurePreconfiguredAdmin(user);
          _currentUser = promoted;
          return promoted;
        }
      }
      await FirebaseAuth.instance.signOut();
      throw StateError('The saved session has no matching user account.');
    }

    final userId = await LocalStore.readString(_sessionKey);
    if (userId == null) return null;
    final users = await _users();
    for (final user in users) {
      if (user.id == userId) {
        final promoted = await _ensurePreconfiguredAdmin(user);
        _currentUser = promoted;
        return promoted;
      }
    }
    await LocalStore.remove(_sessionKey);
    throw StateError('The saved session has no matching user account.');
  }

  static Future<String?> register(
    String name,
    String email,
    String password,
  ) async {
    final users = await _users();
    final normalizedEmail = email.trim().toLowerCase();
    final existing = users.where(
      (user) => user.email == normalizedEmail,
    );
    final existingUser = existing.isEmpty ? null : existing.first;
    final isUnclaimedStaff =
        existingUser != null &&
        existingUser.role == UserRole.staff &&
        !existingUser.hasCredential &&
        existingUser.passwordSalt.isEmpty &&
        existingUser.passwordHash.isEmpty;
    final isUnclaimedAdmin =
        existingUser != null &&
        _preconfiguredAdminEmails.contains(normalizedEmail) &&
        existingUser.role == UserRole.admin &&
        !existingUser.hasCredential &&
        existingUser.passwordSalt.isEmpty &&
        existingUser.passwordHash.isEmpty;

    if (_useFirebase) {
      if (existingUser != null && !isUnclaimedStaff && !isUnclaimedAdmin) {
        return 'An account with this email already exists.';
      }
      try {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
              email: normalizedEmail,
              password: password,
            );
        await credential.user?.updateDisplayName(name.trim());
        final user = UserRecord(
          id: credential.user!.uid,
          name: name.trim(),
          email: normalizedEmail,
          passwordSalt: '',
          passwordHash: '',
          hasCredential: true,
          role: isUnclaimedStaff
              ? UserRole.staff
              : isUnclaimedAdmin
              ? UserRole.admin
              : UserRole.student,
        );
        users.removeWhere(
          (item) => item.id == user.id || item.email == normalizedEmail,
        );
        users.add(user);
        await _writeUsers(users);
        return null;
      } on FirebaseAuthException catch (error) {
        return _authMessage(error);
      }
    }

    final existingIndex = users.indexWhere(
      (user) => user.email == normalizedEmail,
    );
    final salt = _makeSalt();
    if (existingIndex >= 0) {
      final existingLocal = users[existingIndex];
      final isUnclaimedLocalStaff =
          existingLocal.role == UserRole.staff &&
          existingLocal.passwordSalt.isEmpty &&
          existingLocal.passwordHash.isEmpty;
      final isUnclaimedLocalAdmin =
          _preconfiguredAdminEmails.contains(normalizedEmail) &&
          existingLocal.role == UserRole.admin &&
          existingLocal.passwordSalt.isEmpty &&
          existingLocal.passwordHash.isEmpty;
      if (!isUnclaimedLocalStaff && !isUnclaimedLocalAdmin) {
        return 'An account with this email already exists.';
      }
      users[existingIndex] = UserRecord(
        id: existingLocal.id,
        name: name.trim(),
        email: existingLocal.email,
        passwordSalt: salt,
        passwordHash: _hash(password, salt),
        role: isUnclaimedLocalAdmin ? UserRole.admin : UserRole.staff,
      );
    } else {
      users.add(
        UserRecord(
          id: LocalStore.createId(),
          name: name.trim(),
          email: normalizedEmail,
          passwordSalt: salt,
          passwordHash: _hash(password, salt),
          role: UserRole.student,
        ),
      );
    }
    await LocalStore.writeRecords(
      _usersKey,
      users.map((record) => record.toJson()).toList(),
    );
    return null;
  }

  static Future<UserRecord> bootstrapAdmin({
    required String name,
    required String email,
    required String password,
  }) async {
    if (await hasUsableAccounts()) {
      throw StateError(
        'Initial admin setup is closed because an account already exists.',
      );
    }

    if (_useFirebase) {
      final normalizedEmail = email.trim().toLowerCase();
      try {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(
              email: normalizedEmail,
              password: password,
            );
        await credential.user?.updateDisplayName(name.trim());
        final admin = UserRecord(
          id: credential.user!.uid,
          name: name.trim(),
          email: normalizedEmail,
          passwordSalt: '',
          passwordHash: '',
          hasCredential: true,
          role: UserRole.admin,
        );
        final users = await _users(provisionStaff: false);
        users.removeWhere(
          (user) => user.id == admin.id || user.email == normalizedEmail,
        );
        users.add(admin);
        await _writeUsers(users);
        await LocalStore.writeString(_sessionKey, admin.id);
        _currentUser = admin;
        return admin;
      } on FirebaseAuthException catch (error) {
        throw StateError(_authMessage(error));
      }
    }

    final users = await _users();
    final salt = _makeSalt();
    final admin = UserRecord(
      id: LocalStore.createId(),
      name: name.trim(),
      email: email.trim().toLowerCase(),
      passwordSalt: salt,
      passwordHash: _hash(password, salt),
      role: UserRole.admin,
    );
    users.add(admin);
    await LocalStore.writeRecords(
      _usersKey,
      users.map((user) => user.toJson()).toList(),
    );
    await LocalStore.writeString(_sessionKey, admin.id);
    _currentUser = admin;
    return admin;
  }

  static Future<UserRecord?> login(
    String email,
    String password, {
    bool rememberMe = true,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (_useFirebase) {
      try {
        final credential = await FirebaseAuth.instance
            .signInWithEmailAndPassword(
              email: normalizedEmail,
              password: password,
            );
        final users = await _users(provisionStaff: false);
        for (final user in users) {
          if (user.id == credential.user!.uid) {
            final promoted = await _ensurePreconfiguredAdmin(user);
            await LocalStore.writeString(_sessionKey, promoted.id);
            _currentUser = promoted;
            return promoted;
          }
        }
        throw StateError('Your account profile could not be found.');
      } on FirebaseAuthException {
        return null;
      }
    }

    final users = await _users();
    for (final user in users) {
      if (user.email == normalizedEmail &&
          _hash(password, user.passwordSalt) == user.passwordHash) {
        final promoted = await _ensurePreconfiguredAdmin(user);
        if (rememberMe) {
          await LocalStore.writeString(_sessionKey, promoted.id);
        } else {
          await LocalStore.remove(_sessionKey);
        }
        _currentUser = promoted;
        return promoted;
      }
    }
    return null;
  }

  static Future<UserRecord> updateProfile({
    required String name,
    required String email,
  }) async {
    final current = _currentUser;
    if (current == null) throw const AccessDeniedException();

    final trimmedName = name.trim();
    final normalizedEmail = email.trim().toLowerCase();
    if (trimmedName.isEmpty) {
      throw StateError('Please enter your name.');
    }
    if (!normalizedEmail.contains('@') || !normalizedEmail.contains('.')) {
      throw StateError('Please enter a valid email.');
    }
    if (_preconfiguredStaffEmails.contains(current.email) &&
        normalizedEmail != current.email) {
      throw StateError('This staff email is managed by the administrator.');
    }

    final users = await _users();
    final index = users.indexWhere((user) => user.id == current.id);
    if (index < 0) {
      throw StateError('Your account could not be found.');
    }
    if (users.any(
      (user) => user.id != current.id && user.email == normalizedEmail,
    )) {
      throw StateError('An account with this email already exists.');
    }

    final updated = current.copyWith(name: trimmedName, email: normalizedEmail);
    if (_useFirebase) {
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser == null || firebaseUser.uid != current.id) {
        throw const AccessDeniedException();
      }
      try {
        if (normalizedEmail != current.email) {
          await firebaseUser.verifyBeforeUpdateEmail(normalizedEmail);
        }
        await firebaseUser.updateDisplayName(trimmedName);
        users[index] = updated;
        await _writeUsers(users);
        _currentUser = updated;
        return updated;
      } on FirebaseAuthException catch (error) {
        throw StateError(_authMessage(error));
      }
    }

    users[index] = updated;
    await _writeUsers(users);
    _currentUser = updated;
    return updated;
  }

  static Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final current = _currentUser;
    if (current == null) throw const AccessDeniedException();
    if (newPassword.length < 6) {
      throw StateError('New password must be at least 6 characters.');
    }

    if (_useFirebase) {
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser == null || firebaseUser.uid != current.id) {
        throw const AccessDeniedException();
      }
      try {
        final credential = EmailAuthProvider.credential(
          email: current.email,
          password: currentPassword,
        );
        await firebaseUser.reauthenticateWithCredential(credential);
        await firebaseUser.updatePassword(newPassword);
        final users = await _users();
        final index = users.indexWhere((user) => user.id == current.id);
        if (index >= 0) {
          users[index] = current.copyWith(hasCredential: true);
          await _writeUsers(users);
          _currentUser = users[index];
        }
      } on FirebaseAuthException catch (error) {
        throw StateError(_authMessage(error));
      }
      return;
    }

    if (current.passwordHash.isEmpty) {
      throw StateError('Set your staff password through registration first.');
    }
    if (_hash(currentPassword, current.passwordSalt) != current.passwordHash) {
      throw StateError('Current password is incorrect.');
    }

    final users = await _users();
    final index = users.indexWhere((user) => user.id == current.id);
    if (index < 0) {
      throw StateError('Your account could not be found.');
    }

    final salt = _makeSalt();
    final updated = current.copyWith(
      passwordSalt: salt,
      passwordHash: _hash(newPassword, salt),
    );
    users[index] = updated;
    await _writeUsers(users);
    _currentUser = updated;
  }

  static Future<void> signOut() async {
    if (_useFirebase) await FirebaseAuth.instance.signOut();
    await LocalStore.remove(_sessionKey);
    _currentUser = null;
  }

  static void requireStaff() {
    if (!canReview) throw const AccessDeniedException();
  }

  static void requireAdmin() {
    if (!canManageRoles) throw const AccessDeniedException();
  }

  static Future<List<UserRecord>> allUsers() async {
    requireAdmin();
    return List<UserRecord>.unmodifiable(await _users());
  }

  static Future<void> updateRole(String userId, UserRole role) async {
    requireAdmin();
    final users = await _users();
    final index = users.indexWhere((user) => user.id == userId);
    if (index < 0) {
      throw ArgumentError.value(userId, 'userId', 'No account exists for ID');
    }
    final updatedUser = users[index].withRole(role);
    users[index] = updatedUser;
    await LocalStore.writeRecords(
      _usersKey,
      users.map((user) => user.toJson()).toList(),
    );
    if (_currentUser?.id == userId) _currentUser = updatedUser;
  }

  static String _authMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'invalid-email':
        return 'Please enter a valid email.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-credential':
        return 'Invalid email or password. Please try again.';
      case 'requires-recent-login':
        return 'Please sign in again before changing this information.';
      default:
        return error.message ?? 'Firebase Authentication error: ${error.code}';
    }
  }

  static String _makeSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(bytes);
  }

  static String _hash(String password, String salt) =>
      sha256.convert(utf8.encode('$salt$password')).toString();
}
