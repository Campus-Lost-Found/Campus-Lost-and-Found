import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'auth_service.dart';
import 'local_store.dart';
import 'lost_report.dart';

const List<String> claimStatuses = <String>['Pending', 'Accepted', 'Rejected'];

class LostReportClaim {
  const LostReportClaim({
    required this.id,
    required this.reportId,
    required this.reportTitle,
    required this.claimantId,
    required this.claimantEmail,
    required this.details,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String reportId;
  final String reportTitle;
  final String claimantId;
  final String claimantEmail;
  final String details;
  final String status;
  final DateTime createdAt;

  factory LostReportClaim.fromJson(Map<String, dynamic> data) =>
      LostReportClaim(
        id: data['id'] as String,
        reportId: data['reportId'] as String,
        reportTitle: data['reportTitle'] as String? ?? 'Unknown item',
        claimantId: data['claimantId'] as String,
        claimantEmail: data['claimantEmail'] as String,
        details: data['details'] as String,
        status: data['status'] as String,
        createdAt: DateTime.parse(data['createdAt'] as String),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'reportId': reportId,
    'reportTitle': reportTitle,
    'claimantId': claimantId,
    'claimantEmail': claimantEmail,
    'details': details,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
  };
}

class LostReportClaimRepository {
  static const String _storageKey = 'campus_find_claims';

  static Future<List<LostReportClaim>> _claims() async {
    final records = await LocalStore.readRecords(_storageKey);
    return records.map(LostReportClaim.fromJson).toList(growable: true);
  }

  static Future<void> _save(List<LostReportClaim> claims) =>
      LocalStore.writeRecords(
        _storageKey,
        claims.map((claim) => claim.toJson()).toList(),
      );

  static Future<List<LostReportClaim>> forCurrentUser() async {
    final user = AuthService.currentUser;
    if (user == null) return const <LostReportClaim>[];
    final claims = await _claims();
    return claims.where((claim) => claim.claimantId == user.id).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// Submits a claim for [report] as the signed-in user (PMCLF-14).
  static Future<LostReportClaim> add({
    required LostReport report,
    required String details,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) throw const AccessDeniedException();
    if (report.ownerId == user.id) {
      throw StateError('You cannot claim your own report.');
    }
    if (report.status == 'Resolved' || report.status == 'Rejected') {
      throw StateError('This item is no longer open for claims.');
    }
    final trimmed = details.trim();
    if (trimmed.length < 10) {
      throw StateError('Please give at least 10 characters of proof.');
    }

    final claims = await _claims();
    final alreadyPending = claims.any(
      (claim) =>
          claim.claimantId == user.id &&
          claim.reportId == report.id &&
          claim.status == 'Pending',
    );
    if (alreadyPending) {
      throw StateError('You already have a pending claim for this item.');
    }

    final claim = LostReportClaim(
      id: LocalStore.createId(),
      reportId: report.id,
      reportTitle: report.title,
      claimantId: user.id,
      claimantEmail: user.email,
      details: trimmed,
      status: 'Pending',
      createdAt: DateTime.now(),
    );
    claims.add(claim);
    await _save(claims);
    return claim;
  }

  static Future<List<LostReportClaim>> allForStaffReview() async {
    if (!AuthService.canReview) throw const AccessDeniedException();
    final claims = await _claims();
    return claims..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  static Future<void> review(String claimId, String status) async {
    if (!AuthService.canReview) throw const AccessDeniedException();
    const allowed = <String>{'Pending', 'Accepted', 'Approved', 'Rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid claim status: $status');
    }

    final claims = await _claims();
    final index = claims.indexWhere((claim) => claim.id == claimId);
    if (index == -1) throw StateError('Claim not found.');

    final existing = claims[index];
    claims[index] = LostReportClaim(
      id: existing.id,
      reportId: existing.reportId,
      reportTitle: existing.reportTitle,
      claimantId: existing.claimantId,
      claimantEmail: existing.claimantEmail,
      details: existing.details,
      status: status,
      createdAt: existing.createdAt,
    );
    await _save(claims);
  }
}

/// Asks for proof of ownership and saves the claim (PMCLF-14).
Future<LostReportClaim?> showClaimDialog(
  BuildContext context,
  LostReport report,
) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) =>
      messenger.showSnackBar(SnackBar(content: Text(message)));

  final user = AuthService.currentUser;
  if (user == null) {
    say('Please sign in to claim an item.');
    return null;
  }
  if (report.ownerId == user.id) {
    say('You cannot claim your own report.');
    return null;
  }

  final details = await showDialog<String>(
    context: context,
    builder: (_) => _ClaimDialog(report: report),
  );
  if (details == null) return null;

  try {
    final claim = await LostReportClaimRepository.add(
      report: report,
      details: details,
    );
    say('Claim submitted. Staff will review it.');
    return claim;
  } on StateError catch (error) {
    say(error.message);
  } on AccessDeniedException {
    say('Please sign in to claim an item.');
  }
  return null;
}

class _ClaimDialog extends StatefulWidget {
  const _ClaimDialog({required this.report});

  final LostReport report;

  @override
  State<_ClaimDialog> createState() => _ClaimDialogState();
}

class _ClaimDialogState extends State<_ClaimDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Claim this item'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.report.title, style: AppText.title),
              const SizedBox(height: AppSpace.xs),
              const Text(
                'Describe something only the real owner would know. '
                'Only you and staff can see this.',
                style: AppText.muted,
              ),
              const SizedBox(height: AppSpace.md),
              TextFormField(
                key: const Key('claim_details'),
                controller: _controller,
                maxLines: 4,
                decoration: AppStyle.field(
                  'Proof of ownership',
                  hint: 'Colour, brand, contents, marks, serial number...',
                ),
                validator: (value) => (value == null || value.trim().length < 10)
                    ? 'Please give at least 10 characters'
                    : null,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('claim_submit'),
          onPressed: _submit,
          child: const Text('Submit claim'),
        ),
      ],
    );
  }
}

class MyClaimsPage extends StatefulWidget {
  const MyClaimsPage({super.key});

  @override
  State<MyClaimsPage> createState() => _MyClaimsPageState();
}

class _MyClaimsPageState extends State<MyClaimsPage> {
  late Future<List<LostReportClaim>> _claimsFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _claimsFuture = LostReportClaimRepository.forCurrentUser();
  }

  Future<void> _updateStatus(String claimId, String newStatus) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await LostReportClaimRepository.review(claimId, newStatus);
      setState(_reload);
      messenger.showSnackBar(
        SnackBar(content: Text('Claim marked as $newStatus.')),
      );
    } on AccessDeniedException {
      messenger.showSnackBar(
        const SnackBar(content: Text('Only authorized staff can review claims.')),
      );
    }
  }

  Color _statusColor(String status) => switch (status) {
    'Accepted' || 'Approved' => AppColors.success,
    'Rejected' => AppColors.danger,
    _ => AppColors.warning,
  };

  Color _statusBackground(String status) => switch (status) {
    'Accepted' || 'Approved' => AppColors.successSoft,
    'Rejected' => AppColors.dangerSoft,
    _ => AppColors.warningSoft,
  };

  @override
  Widget build(BuildContext context) {
    final user = AuthService.currentUser;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('My Claims')),
      body: user == null
          ? const Center(child: Text('Please log in to view your claims.'))
          : FutureBuilder<List<LostReportClaim>>(
              future: _claimsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final claims = snapshot.data ?? const <LostReportClaim>[];
                if (claims.isEmpty) {
                  return const Center(
                    child: Text('You have not submitted any claims yet.'),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  itemCount: claims.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AppSpace.md),
                  itemBuilder: (context, index) {
                    final claim = claims[index];
                    return Container(
                      padding: const EdgeInsets.all(AppSpace.lg),
                      decoration: AppStyle.card(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  claim.reportTitle,
                                  style: AppText.title,
                                ),
                              ),
                              AppStatusChip(
                                label: claim.status,
                                color: _statusColor(claim.status),
                                background: _statusBackground(claim.status),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.xs),
                          Text(
                            'Claim ID: ${claim.id}',
                            style: AppText.muted,
                          ),
                          const SizedBox(height: AppSpace.sm),
                          Text(claim.details, style: AppText.body),
                          if (AuthService.canReview &&
                              claim.status == 'Pending') ...[
                            const SizedBox(height: AppSpace.md),
                            Wrap(
                              spacing: AppSpace.sm,
                              children: [
                                FilledButton(
                                  onPressed: () =>
                                      _updateStatus(claim.id, 'Accepted'),
                                  child: const Text('Accept'),
                                ),
                                OutlinedButton(
                                  onPressed: () =>
                                      _updateStatus(claim.id, 'Rejected'),
                                  child: const Text('Reject'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                );
              },
            ),
    );
  }
}
