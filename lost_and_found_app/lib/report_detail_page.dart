import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'claim_report.dart';
import 'lost_report.dart';

Future<void> openReportDetail(
  BuildContext context,
  LostReport report, {
  VoidCallback? onClaim,
}) {
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => ReportDetailPage(report: report, onClaim: onClaim),
    ),
  );
}

class ReportDetailPage extends StatelessWidget {
  const ReportDetailPage({super.key, required this.report, this.onClaim});

  final LostReport report;
  final VoidCallback? onClaim;

  bool get _isOwner => AuthService.currentUser?.id == report.ownerId;
  bool get _canClaim =>
      !_isOwner &&
      !AuthService.canManageRoles &&
      report.status != 'Resolved' &&
      report.status != 'Rejected';

  Color get _statusColor => switch (report.status) {
    'Resolved' => AppColors.success,
    'Rejected' => AppColors.danger,
    'Under Review' => AppColors.warning,
    _ => AppColors.primaryBright,
  };

  Color get _statusBackground => switch (report.status) {
    'Resolved' => AppColors.successSoft,
    'Rejected' => AppColors.dangerSoft,
    'Under Review' => AppColors.warningSoft,
    _ => AppColors.primarySoft,
  };

  Future<void> _handleClaimTap(BuildContext context) async {
    final claim = await showClaimDialog(context, report);
    if (claim != null) {
      onClaim?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Report details')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(),
                const SizedBox(height: AppSpace.lg),
                _photoCard(),
                _descriptionCard(),
                const SizedBox(height: AppSpace.lg),
                _detailsCard(),
                ..._actions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              AppStatusChip(
                label: report.typeLabel.toUpperCase(),
                color: report.isFound ? AppColors.success : AppColors.primary,
                background: report.isFound
                    ? AppColors.successSoft
                    : AppColors.primarySoft,
              ),
              AppStatusChip(
                label: report.status,
                color: _statusColor,
                background: _statusBackground,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.md),
          Text(report.title, style: AppText.heading),
          const SizedBox(height: AppSpace.xs),
          Text(
            'Reported ${formatReportDate(report.createdAt)}',
            style: AppText.muted,
          ),
        ],
      ),
    );
  }

  Widget _photoCard() {
    final bytes = report.photoBytes;
    if (bytes == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.lg),
      child: Container(
        decoration: AppStyle.card(),
        clipBehavior: Clip.antiAlias,
        child: Image.memory(
          bytes,
          height: 320,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(
            height: 160,
            child: Center(
              child: Icon(Icons.broken_image_outlined, color: AppColors.muted),
            ),
          ),
        ),
      ),
    );
  }

  Widget _descriptionCard() {
    final text = report.description.trim();
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Description', style: AppText.title),
          const SizedBox(height: AppSpace.sm),
          Text(
            text.isEmpty ? 'No description provided.' : text,
            style: AppText.body,
          ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    return Container(
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Item information', style: AppText.title),
          const SizedBox(height: AppSpace.md),
          _row(Icons.category_outlined, 'Category', report.category),
          _row(Icons.place_outlined, 'Location', report.location),
          _row(
            Icons.event_outlined,
            'Date ${report.isFound ? 'found' : 'lost'}',
            formatReportDate(report.dateLost),
          ),
          _row(Icons.info_outline, 'Status', report.status),
          if (_isOwner || AuthService.canReview)
            _row(Icons.person_outline, 'Reported by', report.ownerEmail),
          if (AuthService.canReview) _row(Icons.tag, 'Report ID', report.id),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.muted),
          const SizedBox(width: AppSpace.md),
          SizedBox(width: 110, child: Text(label, style: AppText.muted)),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: AppText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _actions(BuildContext context) {
    if (_isOwner) {
      return <Widget>[
        const SizedBox(height: AppSpace.lg),
        Container(
          padding: const EdgeInsets.all(AppSpace.lg),
          decoration: AppStyle.card(
            color: AppColors.surfaceAlt,
            elevated: false,
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline, color: AppColors.muted),
              SizedBox(width: AppSpace.md),
              Expanded(
                child: Text('This is your report.', style: AppText.body),
              ),
            ],
          ),
        ),
      ];
    }

    return <Widget>[
      const SizedBox(height: AppSpace.lg),
      FilledButton.icon(
        onPressed: _canClaim ? () => _handleClaimTap(context) : null,
        icon: const Icon(Icons.app_registration_outlined),
        label: Text(
          _canClaim
              ? 'Claim this item'
              : AuthService.canManageRoles
              ? 'Admins cannot claim'
              : 'No longer claimable',
        ),
        style: AppStyle.primaryButton(),
      ),
    ];
  }
}