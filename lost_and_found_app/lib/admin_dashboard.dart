import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'claim_report.dart';
import 'lost_report.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminClaimOverview {
  const _AdminClaimOverview(this.claims, this.reportTitles);

  final List<LostReportClaim> claims;
  final Map<String, String> reportTitles;
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late Future<_AdminClaimOverview> _overview;

  @override
  void initState() {
    super.initState();
    _overview = AuthService.canManageRoles
        ? _loadOverview()
        : Future.value(const _AdminClaimOverview(<LostReportClaim>[], {}));
  }

  Future<_AdminClaimOverview> _loadOverview() async {
    final claims = await LostReportClaimRepository.allForStaffReview();
    final reports = await LostReportRepository.allListings(includeClosed: true);
    final reportTitles = <String, String>{
      for (final report in reports) report.id: report.title,
    };
    return _AdminClaimOverview(claims, reportTitles);
  }

  Future<void> _refresh() async {
    setState(() {
      _overview = _loadOverview();
    });
    await _overview;
  }

  Future<void> _updateStatus(LostReportClaim claim, String status) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await LostReportClaimRepository.review(claim.id, status);
      if (!mounted) return;
      setState(() {
        _overview = _loadOverview();
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text('Claim marked as ${ClaimStatus.display(status)}.'),
        ),
      );
    } on StateError catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not update claim: ${error.message}')),
      );
    } on AccessDeniedException {
      messenger.showSnackBar(
        const SnackBar(content: Text('Only administrators can review claims.')),
      );
    }
  }

  int _count(List<LostReportClaim> claims, String status) => claims
      .where((claim) => ClaimStatus.display(claim.status) == status)
      .length;

  Color _statusColor(String status) => switch (ClaimStatus.display(status)) {
    ClaimStatus.accepted => AppColors.success,
    ClaimStatus.rejected => AppColors.danger,
    _ => AppColors.warning,
  };

  Color _statusBackground(String status) =>
      switch (ClaimStatus.display(status)) {
        ClaimStatus.accepted => AppColors.successSoft,
        ClaimStatus.rejected => AppColors.dangerSoft,
        _ => AppColors.warningSoft,
      };

  Widget _statCard(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: AppStyle.card(elevated: false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.muted),
          const SizedBox(height: AppSpace.xs),
          Text(
            value.toString(),
            style: AppText.heading.copyWith(color: color, fontSize: 28),
          ),
        ],
      ),
    );
  }

  Widget _statusButton(
    LostReportClaim claim,
    String label,
    String status,
    IconData icon,
    String actionKey,
  ) {
    final isCurrent = ClaimStatus.display(claim.status) == status;
    final style = status == ClaimStatus.rejected
        ? FilledButton.styleFrom(backgroundColor: AppColors.danger)
        : AppStyle.primaryButton();
    return FilledButton.icon(
      key: Key('admin_claim_${actionKey}_${claim.id}'),
      onPressed: isCurrent ? null : () => _updateStatus(claim, status),
      icon: Icon(icon, size: 16),
      label: Text(label),
      style: style,
    );
  }

  Widget _claimCard(LostReportClaim claim, String reportTitle) {
    return Container(
      key: Key('admin_claim_${claim.id}'),
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: AppStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(reportTitle, style: AppText.title),
              ),
              AppStatusChip(
                label: claim.displayStatus,
                color: _statusColor(claim.status),
                background: _statusBackground(claim.status),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Text('Claimed by ${claim.claimantEmail}', style: AppText.muted),
          const SizedBox(height: AppSpace.md),
          Text(claim.details, style: AppText.body),
          const SizedBox(height: AppSpace.sm),
          Text(claim.statusDetails, style: AppText.muted),
          const SizedBox(height: AppSpace.sm),
          Text(
            'Submitted ${formatReportDate(claim.createdAt)} · '
            'Updated ${formatReportDate(claim.updatedAt)}',
            style: AppText.muted,
          ),
          if (claim.reviewedBy != null &&
              claim.reviewedBy!.trim().isNotEmpty) ...[
            const SizedBox(height: AppSpace.xs),
            Text('Reviewed by ${claim.reviewedBy}', style: AppText.muted),
          ],
          const SizedBox(height: AppSpace.md),
          Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            children: [
              _statusButton(
                claim,
                'Mark pending',
                ClaimStatus.pending,
                Icons.hourglass_empty,
                'pending',
              ),
              _statusButton(
                claim,
                'Accept',
                ClaimStatus.accepted,
                Icons.check_circle_outline,
                'accept',
              ),
              _statusButton(
                claim,
                'Reject',
                ClaimStatus.rejected,
                Icons.cancel_outlined,
                'reject',
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.canManageRoles) return const AccessDeniedPage();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        title: const Text('Admin dashboard'),
        actions: [
          IconButton(
            key: const Key('admin_dashboard_refresh'),
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<_AdminClaimOverview>(
        future: _overview,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            if (snapshot.error is AccessDeniedException) {
              return const AccessDeniedPage();
            }
            return Center(
              child: Text('Could not load claims: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final claims = snapshot.data!.claims;
          final reportTitles = snapshot.data!.reportTitles;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.xl),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Claim overview', style: AppText.heading),
                    const SizedBox(height: AppSpace.lg),
                    Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.md,
                      children: [
                        SizedBox(
                          width: 160,
                          child: _statCard(
                            'Total',
                            claims.length,
                            AppColors.primaryBright,
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: _statCard(
                            'Pending',
                            _count(claims, ClaimStatus.pending),
                            AppColors.warning,
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: _statCard(
                            'Accepted',
                            _count(claims, ClaimStatus.accepted),
                            AppColors.success,
                          ),
                        ),
                        SizedBox(
                          width: 160,
                          child: _statCard(
                            'Rejected',
                            _count(claims, ClaimStatus.rejected),
                            AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpace.xl),
                    Text('Claims', style: AppText.title),
                    const SizedBox(height: AppSpace.md),
                    if (claims.isEmpty)
                      const AppEmptyState(
                        icon: Icons.assignment_outlined,
                        title: 'No claims yet.',
                        message: 'Submitted claims will appear here.',
                      )
                    else
                      for (final claim in claims) ...[
                        _claimCard(
                          claim,
                          reportTitles[claim.reportId] ??
                              'Report ${claim.reportId}',
                        ),
                        const SizedBox(height: AppSpace.md),
                      ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
