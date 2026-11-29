import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:lost_and_found_app/admin_dashboard.dart';
import 'package:lost_and_found_app/firebase/auth_service.dart';
import 'package:lost_and_found_app/claim_report.dart';
import 'package:lost_and_found_app/main.dart';
import 'package:lost_and_found_app/lost_report.dart';
import 'package:lost_and_found_app/local_store.dart';
import 'package:lost_and_found_app/profile_page.dart';
import 'package:lost_and_found_app/user_access.dart';

void main() {
  setUp(() {
    LostReportRepository.demoSeedingEnabled = false;
  });

  tearDown(() {
    LostReportRepository.demoSeedingEnabled = true;
  });

  test(
    'Local signup defaults to student and only admin can assign roles',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();

      final admin = await AuthService.bootstrapAdmin(
        name: 'Initial Admin',
        email: 'admin@cadt.edu.kh',
        password: 'admin-pass-123',
      );
      expect(admin.role, UserRole.admin);
      await expectLater(
        AuthService.bootstrapAdmin(
          name: 'Second Admin',
          email: 'other-admin@cadt.edu.kh',
          password: 'another-pass-123',
        ),
        throwsA(isA<StateError>()),
      );

      expect(
        await AuthService.register(
          'Campus Student',
          'student@gmail.com',
          'student-pass-123',
        ),
        isNull,
      );
      final student = await AuthService.login(
        'student@gmail.com',
        'student-pass-123',
      );
      expect(student?.role, UserRole.student);
      await expectLater(
        AuthService.updateRole(student!.id, UserRole.staff),
        throwsA(isA<AccessDeniedException>()),
      );

      await AuthService.login('admin@cadt.edu.kh', 'admin-pass-123');
      await AuthService.updateRole(student.id, UserRole.staff);
      final users = await AuthService.allUsers();
      expect(
        users.singleWhere((user) => user.id == student.id).role,
        UserRole.staff,
      );
      await AuthService.signOut();
      final staff = await AuthService.login(
        'student@gmail.com',
        'student-pass-123',
      );
      expect(staff?.role, UserRole.staff);
    },
  );

  test(
    'Existing accounts stay signed in and first run requires sign up',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      await AuthService.initialize();

      await AuthService.register(
        'Returning Student',
        'returning@gmail.com',
        'returning-pass-123',
      );
      expect(await AuthService.hasUsableAccounts(), isTrue);
      final user = await AuthService.login(
        'returning@gmail.com',
        'returning-pass-123',
        rememberMe: true,
      );
      AuthService.setCurrentUserForTesting(null);

      final restored = await AuthService.restoreSession();
      expect(restored?.id, user!.id);
      expect(AuthService.currentUser?.email, 'returning@gmail.com');

      await AuthService.signOut();
      AuthService.setCurrentUserForTesting(null);
      expect(await AuthService.restoreSession(), isNull);
    },
  );

  testWidgets(
    'Preconfigured admin can set password and open admin dashboard',
    (WidgetTester tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      tester.view.physicalSize = const Size(900, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() {
        AuthService.setCurrentUserForTesting(null);
        LostReportSession.signOut();
      });

      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Campus Admin');
      await tester.enterText(fields.at(1), 'admin@cadt.edu.kh');
      await tester.enterText(fields.at(2), 'admin-pass-123');
      await tester.enterText(fields.at(3), 'admin-pass-123');
      expect(
        find.text(
          'This email has a preset role. First-time users can create a password here.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(AuthService.currentUser?.role, UserRole.admin);
      expect(find.text('Admin Dashboard'), findsOneWidget);

      await AuthService.signOut();
      AuthService.setCurrentUserForTesting(null);
      final signedIn = await AuthService.login(
        'admin@cadt.edu.kh',
        'admin-pass-123',
      );
      expect(signedIn?.role, UserRole.admin);
    },
  );

  test('Local admin account can be reset for fresh signup', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    expect(
      await AuthService.register(
        'Old Admin',
        'admin@cadt.edu.kh',
        'old-pass-123',
      ),
      isNull,
    );
    expect(
      (await AuthService.login(
        'admin@cadt.edu.kh',
        'old-pass-123',
      ))?.role,
      UserRole.admin,
    );

    await AuthService.deleteLocalAccount('admin@cadt.edu.kh');
    expect(
      await AuthService.login('admin@cadt.edu.kh', 'old-pass-123'),
      isNull,
    );
    expect(
      await AuthService.register(
        'Fresh Admin',
        'admin@cadt.edu.kh',
        'fresh-pass-123',
      ),
      isNull,
    );
    expect(
      (await AuthService.login(
        'admin@cadt.edu.kh',
        'fresh-pass-123',
      ))?.role,
      UserRole.admin,
    );
  });

  test('Legacy student on admin email is promoted at login', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await AuthService.register(
      'Legacy Admin',
      'admin@cadt.edu.kh',
      'legacy-pass-123',
    );
    final users = (await LocalStore.readRecords('campus_find_users'))
        .map(UserRecord.fromJson)
        .map(
          (user) => user.email == 'admin@cadt.edu.kh'
              ? user.withRole(UserRole.student)
              : user,
        )
        .toList();
    await LocalStore.writeRecords(
      'campus_find_users',
      users.map((user) => user.toJson()).toList(),
    );

    final signedIn = await AuthService.login(
      'admin@cadt.edu.kh',
      'legacy-pass-123',
    );
    expect(signedIn?.role, UserRole.admin);
    expect(AuthService.currentUser?.role, UserRole.admin);
  });

  testWidgets(
    'Preconfigured staff can set their password through registration',
    (WidgetTester tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      tester.view.physicalSize = const Size(900, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Staff Member');
      await tester.enterText(fields.at(1), 'staff.one@gmail.com');
      await tester.enterText(fields.at(2), 'staff-test-pass-123');
      await tester.enterText(fields.at(3), 'staff-test-pass-123');
      expect(
        find.text(
          'This email has a preset role. First-time users can create a password here.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(
        find.text('Account created! You are now signed in.'),
        findsOneWidget,
      );
      expect(
        (await AuthService.login(
          'staff.one@gmail.com',
          'staff-test-pass-123',
        ))?.role,
        UserRole.staff,
      );
    },
  );

  test(
    'Staff can review local reports and claims but cannot manage roles',
    () async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      AuthService.setCurrentUserForTesting(
        const UserRecord(
          id: 'staff-uid',
          name: 'Staff Member',
          email: 'staff@cadt.edu.kh',
          passwordSalt: '',
          passwordHash: '',
          role: UserRole.staff,
        ),
      );
      addTearDown(() => AuthService.setCurrentUserForTesting(null));

      final report = await LostReportRepository.add(
        title: 'Notebook',
        description: 'Blue notebook',
        category: 'Other',
        dateLost: DateTime(2026, 1, 1),
        location: 'Library',
      );
      final claim = await LostReportClaimRepository.submit(
        reportId: report.id,
        details: 'My initials are on the cover.',
      );
      expect(
        (await LostReportRepository.allForStaffReview()).single.id,
        report.id,
      );
      expect(
        (await LostReportClaimRepository.allForStaffReview()).single.id,
        claim.id,
      );

      await LostReportRepository.review(report.id, 'Resolved');
      await LostReportClaimRepository.review(claim.id, 'Approved');
      await LostReportRepository.edit(
        reportId: report.id,
        title: 'Updated Notebook',
        description: 'Updated blue notebook',
        category: 'Other',
        dateLost: DateTime(2026, 1, 1),
        location: 'Main Library',
      );
      expect(
        (await LostReportRepository.allForStaffReview()).single.status,
        'Resolved',
      );
      final edited = (await LostReportRepository.allForStaffReview()).single;
      expect(edited.title, 'Updated Notebook');
      expect(edited.location, 'Main Library');
      expect(
        (await LostReportClaimRepository.allForStaffReview()).single.status,
        'Approved',
      );
      await LostReportRepository.remove(
        reportId: report.id,
        reason: 'Duplicate listing',
      );
      expect(await LostReportRepository.allForStaffReview(), isEmpty);
      final audit = await LostReportRepository.auditRecords();
      expect(
        audit.any(
          (record) => record.reportId == report.id && record.action == 'Edited',
        ),
        true,
      );
      expect(
        audit.any(
          (record) =>
              record.reportId == report.id &&
              record.action == 'Removed' &&
              record.details.contains('Duplicate listing'),
        ),
        true,
      );
      await expectLater(
        AuthService.updateRole('student-uid', UserRole.staff),
        throwsA(isA<AccessDeniedException>()),
      );
    },
  );

  test('Newest lost report appears first in the owner report list', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'student-uid',
        name: 'Student',
        email: 'student@cadt.edu.kh',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    addTearDown(() => AuthService.setCurrentUserForTesting(null));

    final older = await LostReportRepository.add(
      title: 'Older report',
      description: 'Description',
      category: 'Other',
      dateLost: DateTime(2026, 1, 1),
      location: 'Library',
    );
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final newest = await LostReportRepository.add(
      title: 'Newest report',
      description: 'Description',
      category: 'Other',
      dateLost: DateTime(2026, 1, 2),
      location: 'Cafe',
    );

    final reports = await LostReportRepository.reportsFor('student-uid');
    expect(reports.map((report) => report.id), [newest.id, older.id]);
  });

  testWidgets('My reports shows success confirmation after creation', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'student-uid',
        name: 'Student',
        email: 'student@cadt.edu.kh',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    LostReportSession.signIn('student@cadt.edu.kh');
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    final report = await LostReportRepository.add(
      title: 'Black backpack',
      description: 'Black backpack with a laptop compartment.',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 2),
      location: 'Library',
    );

    await tester.pumpWidget(
      MaterialApp(home: MyReportsPage(newReport: report)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lost report submitted successfully.'), findsOneWidget);
  });

  testWidgets('First run opens sign up', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const LostAndFoundApp(isSignedIn: false, needsSignUp: true),
    );
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
  });

  testWidgets('Login UI renders', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Campus Email'), findsOneWidget);
    expect(find.text('name@gmail.com'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Set up the first administrator'), findsNothing);
  });

  testWidgets('Registration UI opens', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('Gmail address can register through the signup form', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Campus Student');
    await tester.enterText(fields.at(1), 'signup-flow-test@gmail.com');
    await tester.enterText(fields.at(2), 'student-pass-123');
    await tester.enterText(fields.at(3), 'student-pass-123');

    final createAccount = find.widgetWithText(FilledButton, 'Create account');
    await tester.ensureVisible(createAccount);
    await tester.tap(createAccount);
    await tester.pumpAndSettle();

    expect(
      find.text('Account created! You are now signed in.'),
      findsOneWidget,
    );
    expect(AuthService.currentUser?.email, 'signup-flow-test@gmail.com');
    expect(AuthService.currentUser?.role, UserRole.student);
    expect(find.byType(BrowseItemsPage), findsOneWidget);
  });

  testWidgets('Login opens Browse with demo listings', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    LostReportRepository.demoSeedingEnabled = true;
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await AuthService.register(
      'Browse Student',
      'browse-login@gmail.com',
      'student-pass-123',
    );
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'browse-login@gmail.com');
    await tester.enterText(fields.at(1), 'student-pass-123');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.byType(BrowseItemsPage), findsOneWidget);
    expect(find.text('Blue backpack'), findsOneWidget);
  });

  testWidgets('Claim dialog submits details for signed-in user', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const claimant = UserRecord(
      id: 'claim-dialog-uid',
      name: 'Claimant',
      email: 'claim-dialog@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(claimant);
    LostReportSession.signIn(claimant.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    final report = await LostReportRepository.add(
      title: 'Claim dialog backpack',
      description: 'Navy backpack with a name tag',
      category: 'Bags',
      dateLost: DateTime(2026, 2, 2),
      location: 'Library',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const Key('open-claim-dialog'),
              onPressed: () => showClaimDialog(context, report),
              child: const Text('Open claim dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open-claim-dialog')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('claim-details-field')),
      'It has my name tag inside.',
    );
    await tester.tap(find.byKey(const Key('claim-submit-button')));
    await tester.pumpAndSettle();

    final claims = await LostReportClaimRepository.claimsFor(claimant.email);
    expect(claims, hasLength(1));
    expect(claims.single.reportId, report.id);
    expect(claims.single.details, 'It has my name tag inside.');
    expect(find.byKey(const Key('claim-submit-button')), findsNothing);
  });

  testWidgets('Students are denied direct access to staff review', (
    WidgetTester tester,
  ) async {
    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'student-uid',
        name: 'Student',
        email: 'student@cadt.edu.kh',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    addTearDown(() => AuthService.setCurrentUserForTesting(null));
    expect(UserRole.student.canReview, isFalse);
    expect(UserRole.student.canManageRoles, isFalse);
    expect(UserRole.staff.canReview, isTrue);
    expect(UserRole.staff.canManageRoles, isFalse);
    expect(UserRole.admin.canReview, isTrue);
    expect(UserRole.admin.canManageRoles, isTrue);

    await tester.pumpWidget(const MaterialApp(home: StaffReviewPage()));

    expect(find.text('Access denied'), findsNWidgets(2));
    await expectLater(
      LostReportRepository.allForStaffReview(),
      throwsA(isA<AccessDeniedException>()),
    );
    await expectLater(
      LostReportRepository.review('report-id', 'Resolved'),
      throwsA(isA<AccessDeniedException>()),
    );
    await expectLater(
      LostReportClaimRepository.allForStaffReview(),
      throwsA(isA<AccessDeniedException>()),
    );
    await expectLater(
      LostReportClaimRepository.review('claim-id', 'Approved'),
      throwsA(isA<AccessDeniedException>()),
    );
    await expectLater(
      AuthService.updateRole('user-id', UserRole.admin),
      throwsA(isA<AccessDeniedException>()),
    );
    await expectLater(
      AuthService.allUsers(),
      throwsA(isA<AccessDeniedException>()),
    );

    await tester.pumpWidget(const MaterialApp(home: RoleManagementPage()));
    expect(find.text('Access denied'), findsNWidgets(2));
  });

  testWidgets('Students can search listings by title and description', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const student = UserRecord(
      id: 'student-uid',
      name: 'Student',
      email: 'student@cadt.edu.kh',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(student);
    LostReportSession.signIn(student.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await LostReportRepository.add(
      title: 'Lost Wallet',
      description: 'Black leather wallet',
      category: 'Accessories',
      dateLost: DateTime(2026, 1, 1),
      location: 'Library',
    );
    await LostReportRepository.add(
      title: 'Key Ring',
      description: 'Has an engraved serial number',
      category: 'Keys & Fobs',
      dateLost: DateTime(2026, 1, 2),
      location: 'Cafeteria',
    );

    await tester.pumpWidget(const MaterialApp(home: BrowseItemsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);
    expect(find.text('Key Ring'), findsOneWidget);

    final search = find.byKey(const Key('listing-search'));
    await tester.enterText(search, 'wallet');
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);
    expect(find.text('Key Ring'), findsNothing);

    await tester.enterText(search, 'engraved serial');
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsNothing);
    expect(find.text('Key Ring'), findsOneWidget);

    await tester.enterText(search, 'missing item');
    await tester.pumpAndSettle();
    expect(
      find.text('No listings match your search and filters.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('listing-clear-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);
    expect(find.text('Key Ring'), findsOneWidget);

    await tester.enterText(search, 'wallet');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('listing-category-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Accessories').last);
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);
    expect(find.text('Key Ring'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('listing-location-filter')),
      'library',
    );
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('listing-location-filter')),
      'cafeteria',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No listings match your search and filters.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('listing-type-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Found').last);
    await tester.pumpAndSettle();
    expect(
      find.text('No listings match your search and filters.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('listing-clear-filters')));
    await tester.pumpAndSettle();
    expect(find.text('Lost Wallet'), findsOneWidget);
    expect(find.text('Key Ring'), findsOneWidget);
  });

  test('Users can update profile details and change their password', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    await AuthService.register(
      'Original Name',
      'profile@gmail.com',
      'old-pass-123',
    );
    final user = await AuthService.login('profile@gmail.com', 'old-pass-123');
    expect(user, isNotNull);

    final updated = await AuthService.updateProfile(
      name: 'Updated Name',
      email: 'new-profile@gmail.com',
    );
    expect(updated.name, 'Updated Name');
    expect(AuthService.currentUser?.email, 'new-profile@gmail.com');

    await expectLater(
      AuthService.changePassword(
        currentPassword: 'wrong-pass',
        newPassword: 'new-pass-123',
      ),
      throwsA(isA<StateError>()),
    );
    await AuthService.changePassword(
      currentPassword: 'old-pass-123',
      newPassword: 'new-pass-123',
    );
    expect(AuthService.currentUser?.passwordHash, isNot(user!.passwordHash));

    await AuthService.signOut();
    expect(
      await AuthService.login('new-profile@gmail.com', 'new-pass-123'),
      isNotNull,
    );
    expect(
      await AuthService.login('profile@gmail.com', 'old-pass-123'),
      isNull,
    );
  });

  testWidgets('Profile page lets a signed-in user edit personal details', (
    WidgetTester tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await AuthService.register(
      'Profile Student',
      'profile-ui@gmail.com',
      'student-pass-123',
    );
    final user = await AuthService.login(
      'profile-ui@gmail.com',
      'student-pass-123',
    );
    AuthService.setCurrentUserForTesting(user);
    LostReportSession.signIn(user!.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
    await tester.pumpAndSettle();

    expect(find.text('My profile'), findsOneWidget);
    expect(find.byKey(const Key('profile-name-field')), findsOneWidget);
    expect(find.byKey(const Key('password-change-button')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('profile-name-field')),
      'Updated Student',
    );
    final saveButton = find.byKey(const Key('profile-save-button'));
    await tester.ensureVisible(saveButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(AuthService.currentUser?.name, 'Updated Student');
    expect(find.text('Profile updated successfully.'), findsOneWidget);
  });

  test('Report owners can edit their reports but cannot edit others', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const owner = UserRecord(
      id: 'owner-uid',
      name: 'Owner',
      email: 'owner@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(owner);
    addTearDown(() => AuthService.setCurrentUserForTesting(null));

    final report = await LostReportRepository.add(
      title: 'Blue backpack',
      description: 'Blue backpack with a key ring.',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 2),
      location: 'Library',
    );

    await LostReportRepository.edit(
      reportId: report.id,
      title: 'Updated backpack',
      description: 'Updated description',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 2),
      location: 'Main Library',
    );
    final edited = (await LostReportRepository.reportsFor(owner.id)).single;
    expect(edited.title, 'Updated backpack');
    expect(edited.location, 'Main Library');

    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'other-uid',
        name: 'Other Student',
        email: 'other@gmail.com',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    await expectLater(
      LostReportRepository.edit(
        reportId: report.id,
        title: 'Stolen edit',
        description: 'Should fail',
        category: 'Backpack',
        dateLost: DateTime(2026, 1, 2),
        location: 'Cafe',
      ),
      throwsA(isA<AccessDeniedException>()),
    );
  });

  testWidgets('Browse reflects newly reported items without a manual refresh',
      (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const owner = UserRecord(
      id: 'live-owner-uid',
      name: 'Live Owner',
      email: 'live-owner@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(owner);
    LostReportSession.signIn(owner.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await tester.pumpWidget(const MaterialApp(home: BrowseItemsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Live backpack'), findsNothing);

    await LostReportRepository.add(
      title: 'Live backpack',
      description: 'Reported while Browse is open.',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 3),
      location: 'Library',
    );
    await tester.pumpAndSettle();

    expect(find.text('Live backpack'), findsOneWidget);
  });

  test('Report edits can replace or clear photos and notify listeners',
      () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const owner = UserRecord(
      id: 'photo-owner-uid',
      name: 'Photo Owner',
      email: 'photo-owner@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(owner);
    addTearDown(() => AuthService.setCurrentUserForTesting(null));

    final initialRevision = LostReportRepository.revision.value;
    final report = await LostReportRepository.add(
      title: 'Photo report',
      description: 'Report with a photo.',
      category: 'Electronics',
      dateLost: DateTime(2026, 1, 4),
      location: 'Lab',
      photoBytes: Uint8List.fromList(<int>[1, 2, 3]),
      photoName: 'before.png',
    );
    final replacement = Uint8List.fromList(<int>[4, 5, 6]);

    await LostReportRepository.edit(
      reportId: report.id,
      title: 'Photo report',
      description: 'Report with a replaced photo.',
      category: 'Electronics',
      dateLost: DateTime(2026, 1, 4),
      location: 'Lab',
      photoBytes: replacement,
      photoName: 'after.png',
    );
    final edited = (await LostReportRepository.reportsFor(owner.id)).single;
    expect(edited.photoBytes, replacement);
    expect(edited.photoName, 'after.png');

    await LostReportRepository.edit(
      reportId: report.id,
      title: 'Photo report',
      description: 'Report with no photo.',
      category: 'Electronics',
      dateLost: DateTime(2026, 1, 4),
      location: 'Lab',
      clearPhoto: true,
    );
    final cleared = (await LostReportRepository.reportsFor(owner.id)).single;
    expect(cleared.photoBytes, isNull);
    expect(cleared.photoName, isNull);
    expect(LostReportRepository.revision.value, initialRevision + 3);
  });

  test('Only the owner can close a report and closed reports leave listings',
      () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const owner = UserRecord(
      id: 'close-owner-uid',
      name: 'Close Owner',
      email: 'close-owner@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(owner);
    addTearDown(() => AuthService.setCurrentUserForTesting(null));

    final report = await LostReportRepository.add(
      title: 'Closed backpack',
      description: 'No longer available.',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 5),
      location: 'Library',
    );

    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'close-other-uid',
        name: 'Other Student',
        email: 'close-other@gmail.com',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    await expectLater(
      LostReportRepository.closeOwnReport(reportId: report.id),
      throwsA(isA<AccessDeniedException>()),
    );

    AuthService.setCurrentUserForTesting(owner);
    await LostReportRepository.closeOwnReport(reportId: report.id);

    final owned = (await LostReportRepository.reportsFor(owner.id)).single;
    expect(owned.status, LostReportRepository.closedStatus);
    expect(
      (await LostReportRepository.allListings())
          .where((item) => item.id == report.id),
      isEmpty,
    );
    expect(
      (await LostReportRepository.allListings(includeClosed: true))
          .where((item) => item.id == report.id),
      hasLength(1),
    );
  });

  testWidgets('Owner can close a report from manage report details',
      (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const owner = UserRecord(
      id: 'manage-owner-uid',
      name: 'Manage Owner',
      email: 'manage-owner@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(owner);
    LostReportSession.signIn(owner.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    final report = await LostReportRepository.add(
      title: 'Manageable backpack',
      description: 'Ready to be closed.',
      category: 'Backpack',
      dateLost: DateTime(2026, 1, 6),
      location: 'Library',
    );

    await tester.pumpWidget(const MaterialApp(home: MyReportsPage()));
    await tester.pumpAndSettle();

    final viewDetails = find.text('View details');
    await tester.ensureVisible(viewDetails);
    await tester.tap(viewDetails);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('manage_close_report')), findsOneWidget);

    await tester.tap(find.byKey(const Key('manage_close_report')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('close_report_confirm')));
    await tester.pumpAndSettle();

    final updated = (await LostReportRepository.reportsFor(owner.id))
        .firstWhere((item) => item.id == report.id);
    expect(updated.status, LostReportRepository.closedStatus);
  });

  testWidgets('Admin navigation hides claim options', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const admin = UserRecord(
      id: 'admin-nav-uid',
      name: 'Admin',
      email: 'admin-nav@cadt.edu.kh',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.admin,
    );
    AuthService.setCurrentUserForTesting(admin);
    LostReportSession.signIn(admin.email);
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await LostReportRepository.add(
      title: 'Admin navigation calculator',
      description: 'Black calculator',
      category: 'Other',
      dateLost: DateTime(2026, 3, 3),
      location: 'Library',
    );

    await tester.pumpWidget(const MaterialApp(home: BrowseItemsPage()));
    await tester.pumpAndSettle();

    expect(find.text('My Claims'), findsNothing);
    expect(find.text('Admin Dashboard'), findsOneWidget);
    expect(find.text('Claim item'), findsNothing);
    expect(find.text('View details'), findsWidgets);
  });

  testWidgets('Admin dashboard updates claim status', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    const claimant = UserRecord(
      id: 'admin-claim-claimant-uid',
      name: 'Claimant',
      email: 'admin-claim-claimant@gmail.com',
      passwordSalt: '',
      passwordHash: '',
      role: UserRole.student,
    );
    AuthService.setCurrentUserForTesting(claimant);
    LostReportSession.signIn(claimant.email);

    final report = await LostReportRepository.add(
      title: 'Admin dashboard calculator',
      description: 'Black scientific calculator',
      category: 'Other',
      dateLost: DateTime(2026, 1, 7),
      location: 'Library',
    );
    final claim = await LostReportClaimRepository.submit(
      reportId: report.id,
      details: 'It has my name on the back.',
    );

    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'admin-dashboard-uid',
        name: 'Admin',
        email: 'admin-dashboard@cadt.edu.kh',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.admin,
      ),
    );
    addTearDown(() {
      AuthService.setCurrentUserForTesting(null);
      LostReportSession.signOut();
    });

    await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));
    await tester.pumpAndSettle();

    expect(find.text('Admin dashboard'), findsOneWidget);
    expect(
      find.byKey(Key('admin_claim_accept_${claim.id}')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(Key('admin_claim_accept_${claim.id}')));
    await tester.pumpAndSettle();

    final updated = (await LostReportClaimRepository.allForStaffReview())
        .firstWhere((item) => item.id == claim.id);
    expect(ClaimStatus.display(updated.status), ClaimStatus.accepted);
    expect(
      find.descendant(
        of: find.byKey(Key('admin_claim_${claim.id}')),
        matching: find.text(ClaimStatus.accepted),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Students are denied access to admin dashboard', (tester) async {
    AuthService.setCurrentUserForTesting(
      const UserRecord(
        id: 'student-uid',
        name: 'Student',
        email: 'student@cadt.edu.kh',
        passwordSalt: '',
        passwordHash: '',
        role: UserRole.student,
      ),
    );
    addTearDown(() => AuthService.setCurrentUserForTesting(null));

    await tester.pumpWidget(const MaterialApp(home: AdminDashboardPage()));

    expect(find.text('Access denied'), findsNWidgets(2));
    expect(find.byKey(const Key('admin_dashboard_refresh')), findsNothing);
  });

  testWidgets('Browse shows seeded demo reports', (tester) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    LostReportRepository.demoSeedingEnabled = true;

    await LostReportRepository.seedDemoReports();
    final seeded = await LostReportRepository.allListings();
    expect(seeded.map((report) => report.title), contains('Blue backpack'));

    await tester.pumpWidget(const MaterialApp(home: BrowseItemsPage()));
    await tester.pumpAndSettle();

    expect(find.text('Blue backpack'), findsOneWidget);
    expect(find.text('Scientific calculator'), findsOneWidget);
    expect(find.text('Student ID card'), findsOneWidget);
    expect(find.text('Black umbrella'), findsOneWidget);
  });
}
