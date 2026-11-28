import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'auth_service.dart';
import 'found_report.dart';
import 'lost_report.dart';
import 'search_page.dart';
import 'user_access.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AuthService.initialize();
  final user = await AuthService.restoreSession();
  if (user != null) LostReportSession.signIn(user.email);
  runApp(LostAndFoundApp(isSignedIn: user != null));
}

class LostAndFoundApp extends StatelessWidget {
  const LostAndFoundApp({super.key, required this.isSignedIn});

  final bool isSignedIn;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CampusFind · Lost and Found',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.data,
      initialRoute: isSignedIn ? '/home' : '/login',
      routes: <String, WidgetBuilder>{
        '/login': (_) => const LoginPage(),
        '/home': (_) => const MyReportsPage(),
        '/browse': (_) => const BrowseItemsPage(),
        '/report': (_) => const ReportLostPage(),
        '/found': (_) => const CreateFoundReportScreen(),
        '/claims': (_) => const MyClaimsPage(),
        '/staff': (_) => const StaffReviewPage(),
        '/roles': (_) => const RoleManagementPage(),
        '/search': (context) => SearchPage(
          query: (ModalRoute.of(context)?.settings.arguments as String?) ?? '',
        ),
      },
    );
  }
}
