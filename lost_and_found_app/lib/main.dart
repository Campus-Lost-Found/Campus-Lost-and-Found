import 'package:material_ui/material_ui.dart';

import 'admin_dashboard.dart';
import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'firebase/firebase_bootstrap.dart';
import 'found_report.dart';
import 'lost_report.dart';
import 'profile_page.dart';
import 'search_page.dart';
import 'track_claim.dart';
import 'user_access.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeFirebaseBackend();
  await AuthService.initialize();
  UserRecord? user;
  try {
    user = await AuthService.restoreSession();
  } on StateError {
    user = null;
  }
  final hasAccount = await AuthService.hasUsableAccounts();
  if (user != null) {
    LostReportSession.signIn(user.email);
    try {
      await LostReportRepository.seedDemoReports();
    } catch (_) {}
  }
  runApp(LostAndFoundApp(isSignedIn: user != null, needsSignUp: !hasAccount));
}

class LostAndFoundApp extends StatelessWidget {
  const LostAndFoundApp({
    super.key,
    required this.isSignedIn,
    this.needsSignUp = false,
  });

  final bool isSignedIn;
  final bool needsSignUp;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CampusFind · Lost and Found',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.data,
      initialRoute: isSignedIn
          ? '/home'
          : needsSignUp
          ? '/register'
          : '/login',
      routes: <String, WidgetBuilder>{
        '/login': (_) => const LoginPage(),
        '/register': (_) => const RegisterPage(),
        '/home': (_) => const MyReportsPage(),
        '/browse': (_) => const BrowseItemsPage(),
        '/report': (_) => const ReportLostPage(),
        '/found': (_) => const CreateFoundReportScreen(),
        '/claims': (_) => const TrackClaimPage(),
        '/profile': (_) => const ProfilePage(),
        '/staff': (_) => const StaffReviewPage(),
        '/roles': (_) => const RoleManagementPage(),
        '/admin': (_) => const AdminDashboardPage(),
        '/search': (context) => SearchPage(
          query: (ModalRoute.of(context)?.settings.arguments as String?) ?? '',
        ),
      },
    );
  }
}
