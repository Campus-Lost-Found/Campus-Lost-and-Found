import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'claim_report.dart';
import 'lost_report.dart';

class _ClaimOverview {
  const _ClaimOverview(this.claims, this.notifications, this.reportTitles);

  final List<LostReportClaim> claims;
  final List<ClaimNotification> notifications;
  final Map<String, String> reportTitles;
}

class TrackClaimPage extends StatefulWidget {
  const TrackClaimPage({super.key, this.newClaim});

  final LostReportClaim? newClaim;

  @override
  State<TrackClaimPage> createState() => _TrackClaimPageState();
}

class _TrackClaimPageState extends State<TrackClaimPage> {
  late Future<_ClaimOverview> _overview;
  bool _notificationsAnnounced = false;

  @override
  void initState() {
    super.initState();
    _overview = _loadOverview();
  }

  Future<_ClaimOverview> _loadOverview() async {
    final email = _currentClaimantEmail();
    if (email == null) {
      return const _ClaimOverview(
        <LostReportClaim>[],
        <ClaimNotification>[],
        <String, String>{},
      );
    }

    final reports = await LostReportRepository.allListings();
    final reportTitles = <String, String>{
      for (final report in reports) report.id: report.title,
    };
    final claims = await LostReportClaimRepository.claimsFor(email);
    final newClaim = widget.newClaim;
    var visibleClaims = claims;
    if (newClaim != null && newClaim.claimantEmail == email) {
      visibleClaims = claims.where((claim) => claim.id != newClaim.id).toList();
      visibleClaims.insert(0, newClaim);
    }

    final notifications = await ClaimNotificationRepository.unreadFor(email);
    if (notifications.isNotEmpty) {
      await ClaimNotificationRepository.markRead(
        notifications.map((notification) => notification.id),
      );
    }
    return _ClaimOverview(
      List<LostReportClaim>.unmodifiable(visibleClaims),
      notifications,
      reportTitles,
    );
  }

  Future<void> _refresh() async {
    _notificationsAnnounced = false;
    setState(() {
      _overview = _loadOverview();
    });
    await _overview;
  }

  String? _currentClaimantEmail() {
    final userEmail = AuthService.currentUser?.email;
    if (userEmail != null && userEmail.trim().isNotEmpty) {
      return userEmail.trim().toLowerCase();
    }
    final sessionEmail = LostReportSession.email;
    if (sessionEmail != null && sessionEmail.trim().isNotEmpty) {
      return sessionEmail.trim().toLowerCase();
    }
    return null;
  }

  void _announceNotifications(
    BuildContext context,
    List<ClaimNotification> notifications,
  ) {
    if (_notificationsAnnounced || notifications.isEmpty) return;
    _notificationsAnnounced = true;
    final latest = notifications.first;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            notifications.length == 1
                ? '${latest.title}: ${latest.message}'
                : '${notifications.length} claim updates: ${latest.title}.',
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_currentClaimantEmail() == null) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: Column(
          children: [
            const CampusHeader(activeItem: 'My Claims'),
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  child: AppEmptyState(
                    icon: Icons.lock_outline,
                    title: 'Sign in to view your claims',
                    message: 'Your submitted claims appear here after sign in.',
                    action: FilledButton.icon(
                      onPressed: () => Navigator.of(context)
                          .pushNamedAndRemoveUntil('/login', (_) => false),
                      icon: const Icon(Icons.login),
                      label: const Text('Go to sign in'),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          CampusHeader(
            activeItem: 'My Claims',
            onPostLostItem: () => Navigator.of(context).pushNamed('/report'),
            onBrowseItems: () => Navigator.of(context).pushNamed('/browse'),
            onSearch: (query) =>
                Navigator.of(context).pushNamed('/search', arguments: query),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<_ClaimOverview>(
                future: _overview,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _scrollable(
                      child: Center(
                        child: Text(
                          'Could not load claims: ${snapshot.error}',
                        ),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return _scrollable(
                      child: const Center(child: CircularProgressIndicator()),
                    );
                  }

                  final overview = snapshot.data!;
                  _announceNotifications(context, overview.notifications);
                  return _scrollable(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppPageHeader(
                            eyebrow: 'CLAIM TRACKING',
                            title: 'My claims',
                            subtitle:
                                'Follow each claim from submission to the staff decision.',
                            actions: [
                              OutlinedButton.icon(
                                key: const Key('claims-refresh-button'),
                                onPressed: _refresh,
                                icon: const Icon(Icons.refresh, size: 17),
                                label: const Text('Refresh'),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.xl),
                          _stats(overview.claims),
                          if (overview.notifications.isNotEmpty) ...[
                            const SizedBox(height: AppSpace.xl),
                            _notificationBanner(overview.notifications),
                          ],
                          const SizedBox(height: AppSpace.xl),
                          if (overview.claims.isEmpty)
                            const AppEmptyState(
                              key: Key('claims-empty-state'),
                              icon: Icons.app_registration_outlined,
                              title: 'You have no claims yet.',
                              message:
                                  'Find an item and submit a claim to track it here.',
                              action: null,
                            )
                          else
                            for (final claim in overview.claims) ...[
                              _claimCard(
                                context,
                                claim,
                                overview.reportTitles[claim.reportId],
                              ),
                              const SizedBox(height: AppSpace.md),
                            ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scrollable({required Widget child}) {
    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Center(child: child),
    );
  }

  Widget _stats(List<LostReportClaim> claims) {
    int countByStatus(String status) => claims
        .where((claim) => ClaimStatus.display(claim.status) == status)
        .length;

    return Wrap(
      spacing: AppSpace.md,
      runSpacing: AppSpace.md,
      children: [
        AppStatCard(
          label: 'Total claims',
          value: '${claims.length}',
          icon: Icons.app_registration_outlined,
          color: AppColors.primaryBright,
        ),
        AppStatCard(
          label: 'Pending',
          value: '${countByStatus(ClaimStatus.pending)}',
          icon: Icons.schedule,
          color: AppColors.warning,
          background: AppColors.warningSoft,
        ),
        AppStatCard(
          label: 'Accepted',
          value: '${countByStatus(ClaimStatus.accepted)}',
          icon: Icons.check_circle_outline,
          color: AppColors.success,
          background: AppColors.successSoft,
        ),
        AppStatCard(
          label: 'Rejected',
          value: '${countByStatus(ClaimStatus.rejected)}',
          icon: Icons.cancel_outlined,
          color: AppColors.danger,
          background: AppColors.dangerSoft,
        ),
      ],
    );
  }

  Widget _notificationBanner(List<ClaimNotification> notifications) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.notifications_active_outlined,
                color: AppColors.primaryBright,
                size: 20,
              ),
              const SizedBox(width: AppSpace.sm),
              Text(
                notifications.length == 1
                    ? '1 claim update'
                    : '${notifications.length} claim updates',
                style: AppText.title,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          for (final notification in notifications.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.xs),
              child: Text(
                '${notification.title}: ${notification.message}',
                style: AppText.body,
              ),
            ),
        ],
      ),
    );
  }

  Widget _claimCard(
    BuildContext context,
    LostReportClaim claim,
    String? reportTitle,
  ) {
    return Container(
      key: ValueKey<String>('claim_${claim.id}'),
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primarySoft,
                child: Icon(
                  Icons.app_registration_outlined,
                  color: AppColors.primaryBright,
                ),
              ),
              const SizedBox(width: AppSpace.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reportTitle ??
                          (claim.reportId.isEmpty
                              ? 'Claim'
                              : 'Claim for report ${claim.reportId}'),
                      style: AppText.title,
                    ),
                    const SizedBox(height: AppSpace.xs),
                    Text(
                      'Submitted ${formatReportDate(claim.createdAt)}',
                      style: AppText.muted,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              _statusChip(claim),
            ],
          ),
          const SizedBox(height: AppSpace.lg),
          _detailRow(Icons.description_outlined, 'Your claim', claim.details),
          const SizedBox(height: AppSpace.md),
          _detailRow(
            Icons.update_outlined,
            'Status updated',
            _formatDateTime(context, claim.updatedAt),
          ),
          const SizedBox(height: AppSpace.md),
          _detailRow(Icons.notes_outlined, 'Update details', claim.statusDetails),
          if (claim.reviewedBy != null && claim.reviewedBy!.isNotEmpty) ...[
            const SizedBox(height: AppSpace.md),
            _detailRow(
              Icons.person_outline,
              'Reviewed by',
              claim.reviewedBy!,
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(LostReportClaim claim) {
    final status = claim.displayStatus;
    final color = switch (status) {
      ClaimStatus.accepted => AppColors.success,
      ClaimStatus.rejected => AppColors.danger,
      _ => AppColors.warning,
    };
    final background = switch (status) {
      ClaimStatus.accepted => AppColors.successSoft,
      ClaimStatus.rejected => AppColors.dangerSoft,
      _ => AppColors.warningSoft,
    };
    return AppStatusChip(
      label: status,
      color: color,
      background: background,
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: AppSpace.sm),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '$label: ', style: AppText.label),
                TextSpan(text: value, style: AppText.body),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _formatDateTime(BuildContext context, DateTime dateTime) {
    final time = TimeOfDay.fromDateTime(dateTime).format(context);
    return '${formatReportDate(dateTime)} · $time';
  }
}
