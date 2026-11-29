import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'auth_service.dart';
import 'local_store.dart';
import 'lost_report.dart';
import 'track_claim.dart';

abstract final class ClaimStatus {
  static const String pending = 'Pending';
  static const String accepted = 'Accepted';
  static const String approved = 'Approved';
  static const String rejected = 'Rejected';

  static const Set<String> allowed = <String>{
    pending,
    accepted,
    approved,
    rejected,
  };

  static String display(String status) {
    final value = status.trim().toLowerCase();
    if (value == pending.toLowerCase()) return pending;
    if (value == accepted.toLowerCase() || value == approved.toLowerCase()) {
      return accepted;
    }
    if (value == rejected.toLowerCase()) return rejected;
    return status;
  }

  static bool isFinal(String status) {
    final displayed = display(status);
    return displayed == accepted || displayed == rejected;
  }
}

class LostReportClaim {
  const LostReportClaim({
    required this.id,
    required this.reportId,
    required this.claimantId,
    required this.claimantEmail,
    required this.details,
    required this.status,
    required this.createdAt,
    DateTime? updatedAt,
    String? statusDetails,
    this.reviewedBy,
  })  : updatedAt = updatedAt ?? createdAt,
        statusDetails =
            statusDetails ??
            (status == ClaimStatus.pending
                ? 'Claim submitted and awaiting review.'
                : 'Status updated by staff.');

  final String id;
  final String reportId;
  final String claimantId;
  final String claimantEmail;
  final String details;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String statusDetails;
  final String? reviewedBy;

  String get displayStatus => ClaimStatus.display(status);
  bool get isFinal => ClaimStatus.isFinal(status);

  factory LostReportClaim.fromJson(Map<String, dynamic> data) {
    final createdAt = DateTime.parse(data['createdAt'] as String);
    return LostReportClaim(
      id: data['id'] as String,
      reportId: data['reportId'] as String,
      claimantId: data['claimantId'] as String? ?? '',
      claimantEmail: data['claimantEmail'] as String? ?? '',
      details: data['details'] as String? ?? '',
      status: data['status'] as String? ?? ClaimStatus.pending,
      createdAt: createdAt,
      updatedAt: data['updatedAt'] == null
          ? createdAt
          : DateTime.parse(data['updatedAt'] as String),
      statusDetails: data['statusDetails'] as String?,
      reviewedBy: data['reviewedBy'] as String?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'reportId': reportId,
    'claimantId': claimantId,
    'claimantEmail': claimantEmail,
    'details': details,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'statusDetails': statusDetails,
    'reviewedBy': reviewedBy,
  };

  LostReportClaim copyWith({
    String? status,
    DateTime? updatedAt,
    String? statusDetails,
    String? reviewedBy,
  }) {
    return LostReportClaim(
      id: id,
      reportId: reportId,
      claimantId: claimantId,
      claimantEmail: claimantEmail,
      details: details,
      status: status ?? this.status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      statusDetails: statusDetails ?? this.statusDetails,
      reviewedBy: reviewedBy ?? this.reviewedBy,
    );
  }
}

class ClaimNotification {
  const ClaimNotification({
    required this.id,
    required this.claimId,
    required this.reportId,
    required this.recipientEmail,
    required this.title,
    required this.message,
    required this.status,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final String claimId;
  final String reportId;
  final String recipientEmail;
  final String title;
  final String message;
  final String status;
  final DateTime createdAt;
  final bool isRead;

  factory ClaimNotification.fromJson(Map<String, dynamic> data) {
    return ClaimNotification(
      id: data['id'] as String,
      claimId: data['claimId'] as String? ?? '',
      reportId: data['reportId'] as String? ?? '',
      recipientEmail: data['recipientEmail'] as String? ?? '',
      title: data['title'] as String? ?? 'Claim updated',
      message: data['message'] as String? ?? '',
      status: data['status'] as String? ?? ClaimStatus.pending,
      createdAt: DateTime.parse(data['createdAt'] as String),
      isRead: data['isRead'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'claimId': claimId,
    'reportId': reportId,
    'recipientEmail': recipientEmail,
    'title': title,
    'message': message,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'isRead': isRead,
  };

  ClaimNotification markAsRead() => ClaimNotification(
    id: id,
    claimId: claimId,
    reportId: reportId,
    recipientEmail: recipientEmail,
    title: title,
    message: message,
    status: status,
    createdAt: createdAt,
    isRead: true,
  );
}

class ClaimNotificationRepository {
  static const String _storageKey = 'campus_find_claim_notifications';

  static Future<List<ClaimNotification>> _notifications() async {
    final records = await LocalStore.readRecords(_storageKey);
    return records.map(ClaimNotification.fromJson).toList(growable: true);
  }

  static Future<void> _save(List<ClaimNotification> notifications) async {
    await LocalStore.writeRecords(
      _storageKey,
      notifications.map((notification) => notification.toJson()).toList(),
    );
  }

  static Future<void> record({
    required String claimId,
    required String reportId,
    required String recipientEmail,
    required String status,
    required String message,
  }) async {
    if (!ClaimStatus.isFinal(status)) return;

    final displayStatus = ClaimStatus.display(status);
    final notifications = await _notifications();
    notifications.add(
      ClaimNotification(
        id: LocalStore.createId(),
        claimId: claimId,
        reportId: reportId,
        recipientEmail: _normalizeEmail(recipientEmail),
        title:
            displayStatus == ClaimStatus.accepted
                ? 'Claim accepted'
                : 'Claim rejected',
        message: message.trim().isEmpty
            ? 'Your claim is now $displayStatus.'
            : message.trim(),
        status: status,
        createdAt: DateTime.now(),
      ),
    );
    await _save(notifications);
  }

  static Future<List<ClaimNotification>> unreadFor(String email) async {
    final normalizedEmail = _normalizeEmail(email);
    final notifications = await _notifications();
    final unread = notifications
        .where(
          (notification) =>
              !notification.isRead &&
              notification.recipientEmail == normalizedEmail,
        )
        .toList();
    unread.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List<ClaimNotification>.unmodifiable(unread);
  }

  static Future<void> markRead(Iterable<String> ids) async {
    final idSet = ids.toSet();
    if (idSet.isEmpty) return;
    final notifications = await _notifications();
    final updated = notifications
        .map(
          (notification) =>
              idSet.contains(notification.id)
                  ? notification.markAsRead()
                  : notification,
        )
        .toList();
    await _save(updated);
  }

  static String _normalizeEmail(String email) => email.trim().toLowerCase();
}

class LostReportClaimRepository {
  static const String _storageKey = 'campus_find_claims';

  static Future<List<LostReportClaim>> _claims() async {
    final records = await LocalStore.readRecords(_storageKey);
    return records.map(LostReportClaim.fromJson).toList(growable: true);
  }

  static Future<void> _save(List<LostReportClaim> claims) async {
    await LocalStore.writeRecords(
      _storageKey,
      claims.map((claim) => claim.toJson()).toList(),
    );
  }

  static String? get _claimantEmail {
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

  static Future<LostReportClaim> submit({
    required String reportId,
    required String details,
  }) async {
    final normalizedReportId = reportId.trim();
    final normalizedDetails = details.trim();
    if (normalizedReportId.isEmpty) {
      throw ArgumentError.value(reportId, 'reportId', 'Report is required');
    }
    if (normalizedDetails.isEmpty) {
      throw ArgumentError.value(details, 'details', 'Claim details are required');
    }

    final email = _claimantEmail;
    if (email == null) throw const AccessDeniedException();

    final now = DateTime.now();
    final claim = LostReportClaim(
      id: LocalStore.createId(),
      reportId: normalizedReportId,
      claimantId: AuthService.currentUser?.id ?? '',
      claimantEmail: email,
      details: normalizedDetails,
      status: ClaimStatus.pending,
      createdAt: now,
      updatedAt: now,
      statusDetails: 'Claim submitted and awaiting review.',
    );
    final claims = await _claims();
    claims.add(claim);
    await _save(claims);
    return claim;
  }

  static Future<List<LostReportClaim>> claimsFor(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final claims = await _claims();
    final ownedClaims = claims
        .where((claim) => claim.claimantEmail == normalizedEmail)
        .toList();
    _sortNewestFirst(ownedClaims);
    return List<LostReportClaim>.unmodifiable(ownedClaims);
  }

  static Future<List<LostReportClaim>> allForStaffReview() async {
    AuthService.requireStaff();
    final claims = await _claims();
    _sortNewestFirst(claims);
    return List<LostReportClaim>.unmodifiable(claims);
  }

  static Future<LostReportClaim> review(
    String claimId,
    String status, {
    String? details,
  }) async {
    AuthService.requireStaff();
    final normalizedStatus = _canonicalStatus(status);
    if (!ClaimStatus.allowed.contains(normalizedStatus)) {
      throw ArgumentError.value(status, 'status', 'Unsupported claim status');
    }

    final claims = await _claims();
    final index = claims.indexWhere((claim) => claim.id == claimId);
    if (index < 0) {
      throw ArgumentError.value(claimId, 'claimId', 'Claim not found');
    }

    final claim = claims[index];
    final reviewer = AuthService.currentUser?.email ?? 'Staff member';
    final providedDetails = (details ?? '').trim();
    final statusDetails = providedDetails.isEmpty
        ? '${ClaimStatus.display(normalizedStatus)} by $reviewer.'
        : providedDetails;
    final reviewed = claim.copyWith(
      status: normalizedStatus,
      updatedAt: DateTime.now(),
      statusDetails: statusDetails,
      reviewedBy: reviewer,
    );
    claims[index] = reviewed;
    await _save(claims);

    await ClaimNotificationRepository.record(
      claimId: reviewed.id,
      reportId: reviewed.reportId,
      recipientEmail: reviewed.claimantEmail,
      status: reviewed.status,
      message: statusDetails,
    );
    return reviewed;
  }

  static void _sortNewestFirst(List<LostReportClaim> claims) {
    claims.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  static String _canonicalStatus(String status) {
    final value = status.trim();
    for (final allowed in ClaimStatus.allowed) {
      if (allowed.toLowerCase() == value.toLowerCase()) return allowed;
    }
    if (value.toLowerCase() == 'approve') return ClaimStatus.approved;
    if (value.toLowerCase() == 'accept') return ClaimStatus.accepted;
    return value;
  }
}

class MyClaimsPage extends TrackClaimPage {
  const MyClaimsPage({super.key, super.newClaim});
}

Future<LostReportClaim?> showClaimDialog(
  BuildContext context,
  LostReport report,
) async {
  final controller = TextEditingController();
  var errorMessage = '';

  final claim = await showDialog<LostReportClaim>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (builderContext, setState) {
          Future<void> submit() async {
            if (!(Form.maybeOf(builderContext)?.validate() ?? false)) return;
            setState(() => errorMessage = '');
            try {
              final submitted = await LostReportClaimRepository.submit(
                reportId: report.id,
                details: controller.text,
              );
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop(submitted);
              }
            } on StateError catch (error) {
              setState(() => errorMessage = error.message);
            } on AccessDeniedException {
              setState(
                () => errorMessage = 'Please sign in before claiming an item.',
              );
            }
          }

          return AlertDialog(
            title: Text('Claim "${report.title}"'),
            content: Form(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Explain how you know this item is yours. Staff will review your claim.',
                        style: AppText.muted,
                      ),
                      const SizedBox(height: AppSpace.lg),
                      TextFormField(
                        key: const Key('claim-details-field'),
                        controller: controller,
                        maxLines: 4,
                        decoration: AppStyle.field(
                          'Claim details',
                          hint: 'Colour, brand, serial number or markings',
                        ),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                            ? 'Please describe why this item is yours'
                            : null,
                      ),
                      if (errorMessage.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.md),
                        Text(
                          errorMessage,
                          style: const TextStyle(color: AppColors.danger),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                key: const Key('claim-submit-button'),
                onPressed: submit,
                icon: const Icon(Icons.send_outlined, size: 16),
                label: const Text('Submit claim'),
                style: AppStyle.primaryButton(),
              ),
            ],
          );
        },
      );
    },
  );

  controller.dispose();
  if (claim == null || !context.mounted) return claim;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text('Claim submitted. Track its status in My Claims.'),
    ),
  );
  return claim;
}
