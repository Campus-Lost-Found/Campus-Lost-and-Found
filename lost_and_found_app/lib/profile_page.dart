import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'lost_report.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _profileFormKey = GlobalKey<FormState>();
  final _passwordFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _currentPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _confirmPasswordCtrl = TextEditingController();

  bool _savingProfile = false;
  bool _changingPassword = false;
  String? _profileError;
  String? _passwordError;
  String? _passwordSuccess;

  @override
  void initState() {
    super.initState();
    final user = AuthService.currentUser;
    _nameCtrl.text = user?.name ?? '';
    _emailCtrl.text = user?.email ?? '';
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _currentPasswordCtrl.dispose();
    _newPasswordCtrl.dispose();
    _confirmPasswordCtrl.dispose();
    super.dispose();
  }

  bool get _emailLocked => AuthService.isPreconfiguredStaffEmail(
    AuthService.currentUser?.email ?? '',
  );

  Future<void> _saveProfile() async {
    if (!(_profileFormKey.currentState?.validate() ?? false)) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _savingProfile = true;
      _profileError = null;
    });

    try {
      await AuthService.updateProfile(
        name: _nameCtrl.text,
        email: _emailLocked ? AuthService.currentUser!.email : _emailCtrl.text,
      );
      if (!mounted) return;
      setState(() => _savingProfile = false);
      messenger.showSnackBar(
        const SnackBar(content: Text('Profile updated successfully.')),
      );
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _savingProfile = false;
          _profileError = error.message;
        });
      }
    } on AccessDeniedException {
      if (mounted) {
        setState(() {
          _savingProfile = false;
          _profileError = 'Please sign in to manage your profile.';
        });
      }
    }
  }

  Future<void> _changePassword() async {
    if (!(_passwordFormKey.currentState?.validate() ?? false)) return;
    if (_newPasswordCtrl.text != _confirmPasswordCtrl.text) {
      setState(() {
        _passwordError = 'Passwords do not match.';
        _passwordSuccess = null;
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _changingPassword = true;
      _passwordError = null;
      _passwordSuccess = null;
    });

    try {
      await AuthService.changePassword(
        currentPassword: _currentPasswordCtrl.text,
        newPassword: _newPasswordCtrl.text,
      );
      if (!mounted) return;
      setState(() {
        _changingPassword = false;
        _passwordSuccess = 'Password updated successfully.';
        _currentPasswordCtrl.clear();
        _newPasswordCtrl.clear();
        _confirmPasswordCtrl.clear();
      });
      messenger.showSnackBar(
        const SnackBar(content: Text('Password updated successfully.')),
      );
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _changingPassword = false;
          _passwordError = error.message;
        });
      }
    } on AccessDeniedException {
      if (mounted) {
        setState(() {
          _changingPassword = false;
          _passwordError = 'Please sign in to change your password.';
        });
      }
    }
  }

  Future<void> _signOut() async {
    await AuthService.signOut();
    LostReportSession.signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          CampusHeader(
            activeItem: 'My Profile',
            onPostLostItem: () => Navigator.of(context).pushNamed('/report'),
            onBrowseItems: () => Navigator.of(context).pushNamed('/browse'),
            onSearch: (query) =>
                Navigator.of(context).pushNamed('/search', arguments: query),
          ),
          Expanded(
            child: user == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpace.xl),
                      child: AppEmptyState(
                        icon: Icons.person_off_outlined,
                        title: 'Sign in to manage your profile',
                        message: 'Your account details and password settings appear here after sign in.',
                        action: FilledButton.icon(
                          onPressed: () => Navigator.of(context)
                              .pushNamedAndRemoveUntil('/login', (_) => false),
                          icon: const Icon(Icons.login),
                          label: const Text('Go to sign in'),
                        ),
                      ),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const AppPageHeader(
                              eyebrow: 'ACCOUNT',
                              title: 'My profile',
                              subtitle: 'Manage your personal details and account security.',
                            ),
                            const SizedBox(height: AppSpace.xl),
                            _overviewCard(user),
                            const SizedBox(height: AppSpace.xl),
                            _personalDetailsCard(),
                            const SizedBox(height: AppSpace.xl),
                            _passwordCard(),
                            const SizedBox(height: AppSpace.lg),
                            _signOutCard(),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _overviewCard(UserRecord user) {
    final initials = user.name.trim().isEmpty
        ? 'GU'
        : user.name
              .trim()
              .substring(0, user.name.trim().length < 2 ? 1 : 2)
              .toUpperCase();
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.primarySoft,
            child: Text(
              initials,
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(user.name, style: AppText.title),
                const SizedBox(height: AppSpace.xs),
                Text(user.email, style: AppText.muted),
              ],
            ),
          ),
          AppStatusChip(
            label: user.role.label,
            color: AppColors.primary,
            background: AppColors.primarySoft,
          ),
        ],
      ),
    );
  }

  Widget _personalDetailsCard() {
    return Form(
      key: _profileFormKey,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.xl),
        decoration: AppStyle.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Personal details', style: AppText.title),
            const SizedBox(height: AppSpace.xs),
            const Text(
              'Update the information shown on your account.',
              style: AppText.muted,
            ),
            const SizedBox(height: AppSpace.lg),
            if (_profileError != null) ...[
              _errorBanner(_profileError!),
              const SizedBox(height: AppSpace.md),
            ],
            TextFormField(
              key: const Key('profile-name-field'),
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: AppStyle.field('Full name'),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Please enter your name'
                  : null,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              key: const Key('profile-email-field'),
              controller: _emailCtrl,
              enabled: !_emailLocked,
              keyboardType: TextInputType.emailAddress,
              decoration: AppStyle.field(
                'Campus email',
                hint: _emailLocked
                    ? 'Managed by administrator'
                    : 'name@gmail.com',
                prefixIcon: const Icon(Icons.mail_outline, size: 20),
              ),
              validator: (value) {
                if (_emailLocked) return null;
                final email = value?.trim() ?? '';
                if (!email.contains('@') || !email.contains('.')) {
                  return 'Please enter a valid email';
                }
                return null;
              },
            ),
            const SizedBox(height: AppSpace.lg),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('profile-save-button'),
                onPressed: _savingProfile ? null : _saveProfile,
                icon: const Icon(Icons.save_outlined, size: 18),
                label: Text(_savingProfile ? 'Saving...' : 'Save changes'),
                style: AppStyle.primaryButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _passwordCard() {
    return Form(
      key: _passwordFormKey,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.xl),
        decoration: AppStyle.card(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Password', style: AppText.title),
            const SizedBox(height: AppSpace.xs),
            const Text(
              'Use at least six characters for your new password.',
              style: AppText.muted,
            ),
            const SizedBox(height: AppSpace.lg),
            if (_passwordError != null) ...[
              _errorBanner(_passwordError!),
              const SizedBox(height: AppSpace.md),
            ],
            if (_passwordSuccess != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: const Color(0xFFABEFC6)),
                ),
                child: Text(
                  _passwordSuccess!,
                  style: const TextStyle(color: Color(0xFF067647)),
                ),
              ),
              const SizedBox(height: AppSpace.md),
            ],
            TextFormField(
              key: const Key('password-current-field'),
              controller: _currentPasswordCtrl,
              obscureText: true,
              decoration: AppStyle.field(
                'Current password',
                prefixIcon: const Icon(Icons.lock_outline, size: 20),
              ),
              validator: (value) => (value == null || value.isEmpty)
                  ? 'Please enter your current password'
                  : null,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              key: const Key('password-new-field'),
              controller: _newPasswordCtrl,
              obscureText: true,
              decoration: AppStyle.field(
                'New password',
                prefixIcon: const Icon(Icons.lock_reset_outlined, size: 20),
              ),
              validator: (value) => (value == null || value.length < 6)
                  ? 'Password must be at least 6 characters'
                  : null,
            ),
            const SizedBox(height: AppSpace.md),
            TextFormField(
              key: const Key('password-confirm-field'),
              controller: _confirmPasswordCtrl,
              obscureText: true,
              decoration: AppStyle.field(
                'Confirm new password',
                prefixIcon: const Icon(Icons.lock_reset_outlined, size: 20),
              ),
              validator: (value) => value != _newPasswordCtrl.text
                  ? 'Passwords do not match'
                  : null,
            ),
            const SizedBox(height: AppSpace.lg),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: const Key('password-change-button'),
                onPressed: _changingPassword ? null : _changePassword,
                icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 18),
                label: Text(
                  _changingPassword ? 'Updating...' : 'Update password',
                ),
                style: AppStyle.primaryButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _signOutCard() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: AppStyle.card(color: AppColors.surfaceAlt, elevated: false),
      child: Row(
        children: [
          const Icon(Icons.logout_outlined, color: AppColors.muted),
          const SizedBox(width: AppSpace.md),
          const Expanded(
            child: Text('Need to use another account?', style: AppText.body),
          ),
          OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout_outlined, size: 16),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Text(message, style: const TextStyle(color: AppColors.danger)),
    );
  }
}
