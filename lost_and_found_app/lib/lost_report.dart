import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lost_and_found_app/upload_pic.dart';

import 'app_style.dart';
import 'auth_service.dart';
import 'claim_report.dart';
import 'local_store.dart';

const Color _blue = Color(0xFF2563EB);
const Color _lightBlue = Color(0xFFEFF6FF);
const Color _ink = Color(0xFF111827);
const Color _muted = Color(0xFF6B7280);
const Color _border = Color(0xFFE5E7EB);
const Color _success = Color(0xFF16A34A);

class LostReport {
  final String id;
  final String ownerId;
  final String ownerEmail;
  final String title;
  final String description;
  final String category;
  final DateTime dateLost;
  final String location;
  final String status;
  final DateTime createdAt;
  final Uint8List? photoBytes;
  final String? photoName;
  final String type;

  const LostReport({
    required this.id,
    required this.ownerId,
    required this.ownerEmail,
    required this.title,
    required this.description,
    required this.category,
    required this.dateLost,
    required this.location,
    required this.status,
    required this.createdAt,
    this.photoBytes,
    this.photoName,
    this.type = 'lost',
  });

  bool get isFound => type == 'found';
  String get typeLabel => isFound ? 'Found' : 'Lost';

  factory LostReport.fromJson(Map<String, dynamic> data) {
    return LostReport(
      id: data['id'] as String,
      ownerId: data['ownerId'] as String,
      ownerEmail: data['ownerEmail'] as String,
      title: data['title'] as String,
      description: data['description'] as String,
      category: data['category'] as String,
      dateLost: DateTime.parse(data['dateLost'] as String),
      location: data['location'] as String,
      status: data['status'] as String,
      createdAt: DateTime.parse(data['createdAt'] as String),
      photoBytes: data['photoBytes'] == null
          ? null
          : base64Decode(data['photoBytes'] as String),
      photoName: data['photoName'] as String?,
      type: data['type'] as String? ?? 'lost',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerId': ownerId,
    'ownerEmail': ownerEmail,
    'title': title,
    'description': description,
    'category': category,
    'dateLost': dateLost.toIso8601String(),
    'location': location,
    'status': status,
    'createdAt': createdAt.toIso8601String(),
    'photoBytes': photoBytes == null ? null : base64Encode(photoBytes!),
    'photoName': photoName,
    'type': type,
  };
}

class LostReportSession {
  static String? _email;

  static String? get email => _email;

  static void signIn(String email) => _email = email.trim().toLowerCase();

  static void signOut() => _email = null;
}

class LostReportAuditRecord {
  final String id;
  final String reportId;
  final String action;
  final String actorEmail;
  final String details;
  final DateTime createdAt;

  const LostReportAuditRecord({
    required this.id,
    required this.reportId,
    required this.action,
    required this.actorEmail,
    required this.details,
    required this.createdAt,
  });

  factory LostReportAuditRecord.fromJson(Map<String, dynamic> data) =>
      LostReportAuditRecord(
        id: data['id'] as String,
        reportId: data['reportId'] as String,
        action: data['action'] as String,
        actorEmail: data['actorEmail'] as String,
        details: data['details'] as String,
        createdAt: DateTime.parse(data['createdAt'] as String),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'reportId': reportId,
    'action': action,
    'actorEmail': actorEmail,
    'details': details,
    'createdAt': createdAt.toIso8601String(),
  };
}

class LostReportRepository {
  static const String _storageKey = 'campus_find_reports';
  static const String _auditKey = 'campus_find_report_audit';

  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Future<List<LostReport>> _reports() async {
    final records = await LocalStore.readRecords(_storageKey);
    return records.map(LostReport.fromJson).toList(growable: true);
  }

  static Future<void> _save(List<LostReport> reports) async {
    await LocalStore.writeRecords(
      _storageKey,
      reports.map((report) => report.toJson()).toList(),
    );
    revision.value++;
  }

  static Future<List<LostReportAuditRecord>> auditRecords() async {
    AuthService.requireStaff();
    final records = await LocalStore.readRecords(_auditKey);
    return List<LostReportAuditRecord>.unmodifiable(
      records.map(LostReportAuditRecord.fromJson),
    );
  }

  static Future<void> _recordAudit({
    required String reportId,
    required String action,
    required String details,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) throw const AccessDeniedException();
    final records = await LocalStore.readRecords(_auditKey);
    records.add(
      LostReportAuditRecord(
        id: LocalStore.createId(),
        reportId: reportId,
        action: action,
        actorEmail: user.email,
        details: details,
        createdAt: DateTime.now(),
      ).toJson(),
    );
    await LocalStore.writeRecords(_auditKey, records);
  }

  static Future<List<LostReport>> reportsFor(String ownerId) async {
    final reports = await _reports();
    final ownedReports = reports
        .where((report) => report.ownerId == ownerId)
        .toList();
    ownedReports.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List<LostReport>.unmodifiable(ownedReports);
  }

  static Future<List<LostReport>> allListings() async =>
      List<LostReport>.unmodifiable(await _reports());

  static Future<List<LostReport>> allForStaffReview() async {
    AuthService.requireStaff();
    return List<LostReport>.unmodifiable(await _reports());
  }

  static Future<void> review(String reportId, String status) async {
    AuthService.requireStaff();
    const allowedStatuses = {'Open', 'Under Review', 'Resolved', 'Rejected'};
    if (!allowedStatuses.contains(status)) {
      throw ArgumentError.value(status, 'status', 'Unsupported report status');
    }
    final reports = await _reports();
    final index = reports.indexWhere((report) => report.id == reportId);
    if (index < 0) {
      throw ArgumentError.value(reportId, 'reportId', 'Report not found');
    }
    final report = reports[index];
    reports[index] = LostReport(
      id: report.id,
      ownerId: report.ownerId,
      ownerEmail: report.ownerEmail,
      title: report.title,
      description: report.description,
      category: report.category,
      dateLost: report.dateLost,
      location: report.location,
      status: status,
      createdAt: report.createdAt,
      photoBytes: report.photoBytes,
      photoName: report.photoName,
      type: report.type,
    );
    await _save(reports);
  }

  static Future<void> edit({
    required String reportId,
    required String title,
    required String description,
    required String category,
    required DateTime dateLost,
    required String location,
    Uint8List? photoBytes,
    String? photoName,
    bool clearPhoto = false,
  }) async {
    final user = AuthService.currentUser;
    if (user == null) throw const AccessDeniedException();

    final reports = await _reports();
    final index = reports.indexWhere((report) => report.id == reportId);
    if (index < 0) {
      throw ArgumentError.value(reportId, 'reportId', 'Report not found');
    }
    final report = reports[index];
    final isStaff = user.role.canReview;
    final isOwner = report.ownerId.isNotEmpty
        ? report.ownerId == user.id
        : report.ownerEmail.trim().toLowerCase() ==
            user.email.trim().toLowerCase();
    if (!isStaff && !isOwner) throw const AccessDeniedException();

    final edited = LostReport(
      id: report.id,
      ownerId: report.ownerId,
      ownerEmail: report.ownerEmail,
      title: title.trim(),
      description: description.trim(),
      category: category,
      dateLost: DateTime(dateLost.year, dateLost.month, dateLost.day),
      location: location.trim(),
      status: report.status,
      createdAt: report.createdAt,
      photoBytes: clearPhoto ? null : photoBytes ?? report.photoBytes,
      photoName: clearPhoto ? null : photoName ?? report.photoName,
      type: report.type,
    );
    reports[index] = edited;
    await _save(reports);
    await _recordAudit(
      reportId: reportId,
      action: 'Edited',
      details: isStaff
          ? 'Report details updated by staff.'
          : 'Report details updated by owner.',
    );
  }

  static Future<void> remove({
    required String reportId,
    required String reason,
  }) async {
    AuthService.requireStaff();
    final reports = await _reports();
    final index = reports.indexWhere((report) => report.id == reportId);
    if (index < 0) {
      throw ArgumentError.value(reportId, 'reportId', 'Report not found');
    }
    final report = reports[index];
    reports.removeAt(index);
    await _save(reports);
    await _recordAudit(
      reportId: reportId,
      action: 'Removed',
      details:
          'Reason: ${reason.trim().isEmpty ? 'No reason provided' : reason.trim()} '
          'Title: ${report.title}',
    );
  }

  static Future<LostReport> add({
    required String title,
    required String description,
    required String category,
    required DateTime dateLost,
    required String location,
    Uint8List? photoBytes,
    String? photoName,
    String type = 'lost',
  }) async {
    final user = AuthService.currentUser;
    if (user == null) throw const AccessDeniedException();
    final now = DateTime.now();
    final report = LostReport(
      id: LocalStore.createId(),
      ownerId: user.id,
      ownerEmail: user.email,
      title: title.trim(),
      description: description.trim(),
      category: category,
      dateLost: DateTime(dateLost.year, dateLost.month, dateLost.day),
      location: location.trim(),
      status: 'Open',
      createdAt: now,
      photoBytes: photoBytes,
      photoName: photoName,
      type: type,
    );
    final reports = await _reports();
    reports.add(report);
    await _save(reports);
    return report;
  }
}

class _CategoryOption {
  const _CategoryOption({
    required this.value,
    required this.label,
    required this.examples,
    required this.icon,
  });

  final String value;
  final String label;
  final String examples;
  final IconData icon;
}

const List<_CategoryOption> _categoryOptions = <_CategoryOption>[
  _CategoryOption(
    value: 'Electronics',
    label: 'Electronics',
    examples: 'Laptops · Phones · Tablets',
    icon: Icons.laptop_mac,
  ),
  _CategoryOption(
    value: 'Keys & Fobs',
    label: 'Keys & Fobs',
    examples: 'Dorm · Car · Locker',
    icon: Icons.vpn_key,
  ),
  _CategoryOption(
    value: 'Clothing',
    label: 'Clothing',
    examples: 'Jackets · Hoodies · Gym items',
    icon: Icons.checkroom,
  ),
  _CategoryOption(
    value: 'ID / Cards',
    label: 'ID / Cards',
    examples: 'Student passes · Transit cards',
    icon: Icons.credit_card,
  ),
  _CategoryOption(
    value: 'Accessories',
    label: 'Accessories',
    examples: 'Watches · Glasses · Rings',
    icon: Icons.watch,
  ),
  _CategoryOption(
    value: 'Bags',
    label: 'Bags',
    examples: 'Backpacks · Purses · Totes',
    icon: Icons.backpack,
  ),
  _CategoryOption(
    value: 'Audio Gear',
    label: 'Audio Gear',
    examples: 'AirPods · Headphones',
    icon: Icons.headphones,
  ),
  _CategoryOption(
    value: 'Other',
    label: 'Other',
    examples: 'Books · Water bottles',
    icon: Icons.more_horiz,
  ),
];

const List<String> lostReportCategories = <String>[
  'Electronics',
  'Keys & Fobs',
  'Clothing',
  'ID / Cards',
  'Accessories',
  'Bags',
  'Audio Gear',
  'Other',
];

const List<String> _dominantColors = <String>[
  'Space Gray / Slate',
  'Black',
  'Silver',
  'Blue',
  'Red',
  'White',
  'Other',
];

String formatReportDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

bool isOwnReport(LostReport report) {
  final user = AuthService.currentUser;
  if (user == null) return false;
  if (report.ownerId.isNotEmpty && report.ownerId == user.id) return true;
  return report.ownerEmail.trim().isNotEmpty &&
      report.ownerEmail.trim().toLowerCase() ==
          user.email.trim().toLowerCase();
}

Future<bool> showEditReportDialog(
  BuildContext context,
  LostReport report,
) async {
  final titleController = TextEditingController(text: report.title);
  final descriptionController = TextEditingController(
    text: report.description,
  );
  final locationController = TextEditingController(text: report.location);
  final formKey = GlobalKey<FormState>();
  var category = lostReportCategories.contains(report.category)
      ? report.category
      : lostReportCategories.first;
  var dateLost = report.dateLost;
  Uint8List? photoBytes = report.photoBytes;
  String? photoName = report.photoName;
  var clearPhoto = false;
  var errorMessage = '';

  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (builderContext, setState) {
          Future<void> pickDate() async {
            final picked = await showDatePicker(
              context: builderContext,
              initialDate: dateLost,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
              helpText: 'Select date lost',
            );
            if (picked != null) setState(() => dateLost = picked);
          }

          Future<void> pickPhoto() async {
            final uploaded = await Navigator.of(builderContext)
                .push<UploadedPhoto>(
              MaterialPageRoute<UploadedPhoto>(
                builder: (_) => const UploadPicPage(),
              ),
            );
            if (uploaded == null) return;
            setState(() {
              photoBytes = uploaded.bytes;
              photoName = uploaded.name;
              clearPhoto = false;
            });
          }

          Future<void> save() async {
            if (!formKey.currentState!.validate()) return;
            setState(() => errorMessage = '');
            try {
              await LostReportRepository.edit(
                reportId: report.id,
                title: titleController.text,
                description: descriptionController.text,
                category: category,
                dateLost: dateLost,
                location: locationController.text,
                photoBytes: clearPhoto ? null : photoBytes,
                photoName: clearPhoto ? null : photoName,
                clearPhoto: clearPhoto,
              );
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            } on StateError catch (error) {
              setState(() => errorMessage = error.message);
            } on AccessDeniedException {
              setState(
                () => errorMessage = 'You cannot edit this report.',
              );
            }
          }

          return AlertDialog(
            title: const Text('Edit report'),
            content: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 420,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        key: const Key('owner_edit_title'),
                        controller: titleController,
                        decoration: AppStyle.field('Item headline'),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                            ? 'Please enter an item title'
                            : null,
                      ),
                      const SizedBox(height: AppSpace.md),
                      DropdownButtonFormField<String>(
                        initialValue: category,
                        decoration: AppStyle.field('Category'),
                        items: [
                          for (final value in lostReportCategories)
                            DropdownMenuItem<String>(
                              value: value,
                              child: Text(value),
                            ),
                        ],
                        onChanged: (value) {
                          if (value != null) setState(() => category = value);
                        },
                      ),
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        key: const Key('owner_edit_location'),
                        controller: locationController,
                        decoration: AppStyle.field('Location'),
                        validator: (value) =>
                            (value == null || value.trim().isEmpty)
                            ? 'Please enter a location'
                            : null,
                      ),
                      const SizedBox(height: AppSpace.md),
                      InkWell(
                        onTap: pickDate,
                        child: InputDecorator(
                          decoration: AppStyle.field(
                            'Date lost',
                            suffixIcon: const Icon(Icons.calendar_today),
                          ),
                          child: Text(formatReportDate(dateLost)),
                        ),
                      ),
                      const SizedBox(height: AppSpace.md),
                      TextFormField(
                        key: const Key('owner_edit_description'),
                        controller: descriptionController,
                        maxLines: 4,
                        decoration: AppStyle.field('Description'),
                      ),
                      const SizedBox(height: AppSpace.md),
                      Container(
                        key: const Key('owner_edit_photo'),
                        padding: const EdgeInsets.all(AppSpace.md),
                        decoration: AppStyle.card(
                          color: AppColors.surfaceAlt,
                          elevated: false,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Photo',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: AppSpace.sm),
                            if (!clearPhoto && photoBytes != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(
                                  photoBytes!,
                                  height: 160,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              const SizedBox(height: AppSpace.xs),
                              Text(
                                photoName ?? 'Current photo',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ] else
                              Container(
                                height: 120,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: const Center(
                                  child: Icon(
                                    Icons.image_outlined,
                                    color: AppColors.muted,
                                    size: 36,
                                  ),
                                ),
                              ),
                            const SizedBox(height: AppSpace.sm),
                            Wrap(
                              spacing: AppSpace.sm,
                              children: [
                                TextButton.icon(
                                  key: const Key('owner_edit_photo_replace'),
                                  onPressed: pickPhoto,
                                  icon: const Icon(Icons.image_outlined, size: 18),
                                  label: Text(
                                    !clearPhoto && photoBytes != null
                                        ? 'Replace photo'
                                        : 'Add photo',
                                  ),
                                ),
                                if (!clearPhoto && photoBytes != null)
                                  TextButton.icon(
                                    key: const Key('owner_edit_photo_remove'),
                                    onPressed: () => setState(() {
                                      photoBytes = null;
                                      photoName = null;
                                      clearPhoto = true;
                                    }),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                    label: const Text('Remove photo'),
                                  ),
                              ],
                            ),
                          ],
                        ),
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
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                key: const Key('owner_edit_save'),
                onPressed: save,
                icon: const Icon(Icons.save_outlined, size: 16),
                label: const Text('Save changes'),
                style: AppStyle.primaryButton(),
              ),
            ],
          );
        },
      );
    },
  );

  titleController.dispose();
  descriptionController.dispose();
  locationController.dispose();
  return saved ?? false;
}

Future<void> showReportDetailSheet(
  BuildContext context,
  LostReport report, {
  VoidCallback? onChanged,
}) async {
  final isOwner = isOwnReport(report);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) {
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(report.title, style: AppText.heading),
                  ),
                  AppStatusChip(
                    label: report.status,
                    color: report.status == 'Resolved'
                        ? AppColors.success
                        : AppColors.primary,
                    background: report.status == 'Resolved'
                        ? AppColors.successSoft
                        : AppColors.primarySoft,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (report.photoBytes != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.memory(
                    report.photoBytes!,
                    height: 200,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
                ),
              if (report.photoBytes != null) const SizedBox(height: 16),
              Text(report.description, style: AppText.body),
              const SizedBox(height: 16),
              _sheetDetailLine(Icons.category_outlined, report.category),
              _sheetDetailLine(Icons.place_outlined, report.location),
              _sheetDetailLine(
                Icons.event_outlined,
                '${report.typeLabel}: ${formatReportDate(report.dateLost)}',
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('report_detail_action'),
                  onPressed: () async {
                    if (isOwner) {
                      final updated = await showEditReportDialog(
                        sheetContext,
                        report,
                      );
                      if (updated && sheetContext.mounted) {
                        Navigator.pop(sheetContext);
                        onChanged?.call();
                      }
                      return;
                    }
                    final claimed = await showClaimDialog(sheetContext, report);
                    if (claimed != null && sheetContext.mounted) {
                      Navigator.pop(sheetContext);
                    }
                  },
                  icon: Icon(
                    isOwner ? Icons.edit_outlined : Icons.app_registration_outlined,
                  ),
                  label: Text(isOwner ? 'Edit report' : 'Claim this item'),
                  style: AppStyle.primaryButton(),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _sheetDetailLine(IconData icon, String value) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppColors.muted),
        const SizedBox(width: 10),
        Expanded(child: Text(value, style: AppText.body)),
      ],
    ),
  );
}

InputDecoration _fieldDecoration(
  String label, {
  String? hint,
  Widget? suffixIcon,
}) {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: const BorderSide(color: _border),
  );
  return InputDecoration(
    labelText: label,
    hintText: hint,
    suffixIcon: suffixIcon,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: border,
    enabledBorder: border,
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: _blue, width: 1.5),
    ),
  );
}

class _HeaderLink {
  const _HeaderLink(this.label, this.route, this.icon);

  final String label;
  final String route;
  final IconData icon;
}

class CampusHeader extends StatefulWidget {
  const CampusHeader({
    super.key,
    required this.activeItem,
    this.onPostLostItem,
    this.onBrowseItems,
    this.onSearch,
  });

  final String activeItem;
  final VoidCallback? onPostLostItem;
  final VoidCallback? onBrowseItems;
  final ValueChanged<String>? onSearch;

  @override
  State<CampusHeader> createState() => _CampusHeaderState();
}

class _CampusHeaderState extends State<CampusHeader> {
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_HeaderLink> get _links => <_HeaderLink>[
    const _HeaderLink('Browse Items', '/browse', Icons.grid_view_outlined),
    const _HeaderLink('Report Item', '/report', Icons.add_circle_outline),
    const _HeaderLink(
      'Turn In Found Item',
      '/found',
      Icons.find_in_page_outlined,
    ),
    const _HeaderLink(
      'My Claims',
      '/claims',
      Icons.assignment_turned_in_outlined,
    ),
    const _HeaderLink('My Reports', '/home', Icons.description_outlined),
    if (AuthService.canReview)
      const _HeaderLink(
        'Staff Review',
        '/staff',
        Icons.admin_panel_settings_outlined,
      ),
    if (AuthService.canManageRoles)
      const _HeaderLink(
        'Manage Roles',
        '/roles',
        Icons.manage_accounts_outlined,
      ),
  ];

  void _openLink(_HeaderLink link) {
    if (link.label == widget.activeItem) return;
    if (link.route == '/home') {
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (_) => false);
      return;
    }
    if (link.label == 'Browse Items' && widget.onBrowseItems != null) {
      widget.onBrowseItems!();
      return;
    }
    if (link.label == 'Report Item' && widget.onPostLostItem != null) {
      widget.onPostLostItem!();
      return;
    }
    Navigator.of(context).pushNamed(link.route);
  }

  void _openSearch([String? query]) {
    final value = (query ?? _searchController.text).trim();
    if (widget.onSearch != null) {
      widget.onSearch!(value);
      return;
    }
    Navigator.of(context).pushNamed('/search', arguments: value);
  }

  Future<void> _signOut() async {
    await AuthService.signOut();
    LostReportSession.signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final email =
        LostReportSession.email ?? AuthService.currentUser?.email ?? '';
    final localPart = email.split('@').first;
    final initials = localPart.isEmpty
        ? 'GU'
        : localPart
              .substring(0, localPart.length < 2 ? localPart.length : 2)
              .toUpperCase();
    final roleLabel = AuthService.currentRole?.label ?? 'Guest';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.xl,
        vertical: AppSpace.md,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 1400) {
                     return Row(
              children: [
                _brand(),
                const SizedBox(width: 20),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: _menuItems()),
                  ),
                ),
                SizedBox(width: 210, child: _searchField()),
                const SizedBox(width: 8),
                _notifications(context),
                const SizedBox(width: 8),
                _cta(),
                const SizedBox(width: 12),
                _account(initials, email, roleLabel),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _brand(),
                  const Spacer(),
                  _notifications(context),
                  const SizedBox(width: 4),
                  _account(initials, email, roleLabel),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: _searchField()),
                  const SizedBox(width: 8),
                  _cta(compact: true),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: _menuItems()),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _brand() {
    return InkWell(
      onTap: () => Navigator.of(context)
          .pushNamedAndRemoveUntil('/home', (_) => false),
      child: _brandContent(),
    );
  }

  Widget _brandContent() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: <Color>[AppColors.primaryBright, AppColors.primaryDeep],
            ),
            borderRadius: BorderRadius.circular(AppRadius.md),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: Color(0x332563EB),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: const Icon(
            Icons.search_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
        const SizedBox(width: AppSpace.md),
        const Text(
          'CampusFind',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.ink,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm,
            vertical: AppSpace.xs,
          ),
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: const Text(
            'CADT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.primaryBright,
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _menuItems() => <Widget>[
    for (final link in _links) _menuButton(link),
  ];

  Widget _menuButton(_HeaderLink link) {
    final active = link.label == widget.activeItem;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpace.xs),
      child: TextButton.icon(
        onPressed: active ? null : () => _openLink(link),
        icon: Icon(
          link.icon,
          size: 16,
          color: active ? AppColors.primaryBright : AppColors.muted,
        ),
        label: Text(
          link.label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: active ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
        style: TextButton.styleFrom(
          backgroundColor: active ? AppColors.primarySoft : Colors.transparent,
          foregroundColor: active ? AppColors.primaryBright : AppColors.inkSoft,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md,
            vertical: AppSpace.sm + 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        hintText: 'Search lost or found items...',
        hintStyle: AppText.muted,
        prefixIcon: const Icon(Icons.search, size: 18, color: AppColors.muted),
        suffixIcon: IconButton(
          tooltip: 'Search',
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          onPressed: () => _openSearch(),
        ),
        filled: true,
        fillColor: AppColors.surfaceAlt,
        contentPadding: const EdgeInsets.symmetric(vertical: AppSpace.sm + 2),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(
            color: AppColors.primaryBright,
            width: 1.5,
          ),
        ),
      ),
      textInputAction: TextInputAction.search,
      onSubmitted: _openSearch,
    );
  }

  Widget _notifications(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.notifications_none, color: AppColors.muted),
      tooltip: 'Notifications',
      onPressed: () => ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('No new notifications.'))),
    );
  }

  Widget _cta({bool compact = false}) {
    return FilledButton.icon(
      onPressed: widget.onPostLostItem ?? () => _openLink(_links[1]),
      icon: const Icon(Icons.add_rounded, size: 18),
      label: Text(compact ? 'Report' : 'Post Lost Item'),
      style: AppStyle.primaryButton().copyWith(
        padding: WidgetStateProperty.all(
          const EdgeInsets.symmetric(
            horizontal: AppSpace.lg,
            vertical: AppSpace.md,
          ),
        ),
      ),
    );
  }

  Widget _account(String initials, String email, String roleLabel) {
    return PopupMenuButton<String>(
      tooltip: '$email · $roleLabel',
      onSelected: (value) {
        if (value == 'profile') {
          Navigator.of(context).pushNamed('/profile');
        } else if (value == 'sign-out') {
          _signOut();
        }
      },
      itemBuilder: (_) => <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                email,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              Text(roleLabel, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem<String>(
          value: 'profile',
          child: Row(
            children: [
              Icon(Icons.person_outline, size: 18),
              SizedBox(width: 10),
              Text('My profile'),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'sign-out',
          child: Row(
            children: [
              Icon(Icons.logout, size: 18),
              SizedBox(width: 10),
              Text('Sign out'),
            ],
          ),
        ),
      ],
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border, width: 2),
            ),
            child: CircleAvatar(
              radius: 17,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                initials,
                style: const TextStyle(
                  color: AppColors.primaryBright,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          if (!compactMode) ...[
            const SizedBox(width: 8),
            Text(
              roleLabel,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.muted),
          ],
        ],
      ),
    );
  }

  bool get compactMode => MediaQuery.sizeOf(context).width < 1400;
}

class ReportLostPage extends StatefulWidget {
  const ReportLostPage({super.key});

  @override
  State<ReportLostPage> createState() => _ReportLostPageState();
}

class _ReportLostPageState extends State<ReportLostPage> {
  final List<GlobalKey<FormState>> _stepKeys = <GlobalKey<FormState>>[
    GlobalKey<FormState>(),
    GlobalKey<FormState>(),
    GlobalKey<FormState>(),
    GlobalKey<FormState>(),
  ];
  final _titleCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _makeCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  String? _category;
  String? _categoryError;
  String? _color;
  Uint8List? _photoBytes;
  String? _photoName;
  bool _confirmed = false;
  int _currentStep = 0;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descriptionCtrl.dispose();
    _makeCtrl.dispose();
    _dateCtrl.dispose();
    _locationCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(_dateCtrl.text.trim()) ?? today,
      firstDate: DateTime(today.year - 10),
      lastDate: DateTime(today.year + 1, 12, 31),
      helpText: 'Select date lost',
    );
    if (!context.mounted || picked == null) return;
    setState(() => _dateCtrl.text = formatReportDate(picked));
    _stepKeys[1].currentState?.validate();
  }

  Future<void> _openUploadPic() async {
    final uploaded = await Navigator.of(context).push<UploadedPhoto>(
      MaterialPageRoute<UploadedPhoto>(builder: (_) => const UploadPicPage()),
    );
    if (uploaded == null || !mounted) return;

    setState(() {
      _photoBytes = uploaded.bytes;
      _photoName = uploaded.name;
    });
  }

  void _selectCategory(String value) {
    setState(() {
      _category = value;
      _categoryError = null;
    });
  }

  void _saveDraft() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Draft saved for this session.')),
    );
  }

  bool _validateCurrentStep() {
    if (_currentStep == 0) {
      final fieldsValid = _stepKeys[0].currentState?.validate() ?? false;
      if (_category == null) {
        setState(() => _categoryError = 'Select a category');
      }
      return fieldsValid && _category != null;
    }
    if (_currentStep == 3) {
      return _stepKeys[3].currentState?.validate() ?? false;
    }
    return _stepKeys[_currentStep].currentState?.validate() ?? false;
  }

  Future<void> _next() async {
    if (_currentStep == 3) {
      await _submit();
      return;
    }
    if (!_validateCurrentStep()) return;
    setState(() => _currentStep++);
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _back() {
    if (_currentStep == 0) return;
    setState(() => _currentStep--);
  }

  Future<void> _submit() async {
    final email = LostReportSession.email;
    if (email == null || _category == null) return;
    if (!(_stepKeys[3].currentState?.validate() ?? false)) return;

    try {
      final report = await LostReportRepository.add(
        title: _titleCtrl.text,
        description: _descriptionCtrl.text,
        category: _category!,
        dateLost: DateTime.parse(_dateCtrl.text.trim()),
        location: _locationCtrl.text,
        photoBytes: _photoBytes,
        photoName: _photoName,
      );
      if (!mounted) return;
      Navigator.pop(context, report);
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save report: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  Widget _sectionCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: AppStyle.card(),
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = LostReportSession.email != null;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          CampusHeader(
            activeItem: 'Report Item',
            onPostLostItem: () => _scrollCtrl.animateTo(
              0,
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut,
            ),
            onBrowseItems: () => Navigator.of(context).pushNamed('/browse'),
            onSearch: (query) =>
                Navigator.of(context).pushNamed('/search', arguments: query),
          ),
          Expanded(
            child: loggedIn
                ? SingleChildScrollView(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1280),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _titleSection(),
                            const SizedBox(height: 20),
                            _wizard(),
                            const SizedBox(height: 20),
                            _currentStepWidget(),
                            const SizedBox(height: 20),
                            _footer(),
                          ],
                        ),
                      ),
                    ),
                  )
                : const Center(
                    child: Text('Please log in to report a lost item.'),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _titleSection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final legend = _legend();
        if (constraints.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _titleText()),
              const SizedBox(width: 24),
              legend,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [_titleText(), const SizedBox(height: 16), legend],
        );
      },
    );
  }

  Widget _titleText() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('INCIDENT INTAKE', style: AppText.overline),
        const SizedBox(height: AppSpace.sm),
        const Text('Custody & Recovery Intake', style: AppText.heading),
        const SizedBox(height: AppSpace.xs),
        Text('Ticket ID: RW-2024-NEW', style: AppText.muted),
      ],
    );
  }

  Widget _legend() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.md,
      ),
      decoration: AppStyle.card(elevated: false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _legendRow(Colors.red, 'Lost an Item'),
          const SizedBox(height: 8),
          _legendRow(_success, 'Found an Item (Turn In)'),
        ],
      ),
    );
  }

  Widget _legendRow(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(radius: 5, backgroundColor: color),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontSize: 12, color: _ink)),
      ],
    );
  }

  Widget _wizard() {
    const labels = <String>[
      'Item Details',
      'Location & Timing',
      'Proof & Photos',
      'Verification',
    ];
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: AppStyle.card(elevated: false),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Row(
                children: [
                  _stepCircle(i),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'STEP 0${i + 1}',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.8,
                            fontWeight: FontWeight.w700,
                            color: i == _currentStep ? _blue : _muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          labels[i],
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: i == _currentStep
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i <= _currentStep ? _ink : _muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < labels.length - 1)
                    Container(
                      width: 18,
                      height: 2,
                      color: i < _currentStep ? _blue : _border,
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepCircle(int index) {
    final done = index < _currentStep;
    final active = index == _currentStep;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? _success
            : active
            ? _blue
            : const Color(0xFFF3F4F6),
      ),
      child: Center(
        child: done
            ? const Icon(Icons.check, color: Colors.white, size: 18)
            : Text(
                '0${index + 1}',
                style: TextStyle(
                  color: active ? Colors.white : _muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
      ),
    );
  }

  Widget _currentStepWidget() {
    switch (_currentStep) {
      case 1:
        return _locationStep();
      case 2:
        return _proofStep();
      case 3:
        return _verificationStep();
      default:
        return _itemDetailsStep();
    }
  }

  Widget _itemDetailsStep() {
    return Form(
      key: _stepKeys[0],
      child: _sectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Select Item Type',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Choose the category that best matches your item.',
              style: TextStyle(fontSize: 13, color: _muted),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 720
                    ? 4
                    : constraints.maxWidth >= 460
                    ? 3
                    : 2;
                return GridView.builder(
                  key: const Key('lost_report_category'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 2.4,
                  ),
                  itemCount: _categoryOptions.length,
                  itemBuilder: (context, index) {
                    final option = _categoryOptions[index];
                    return _categoryCard(option);
                  },
                );
              },
            ),
            if (_categoryError != null) ...[
              const SizedBox(height: 8),
              Text(
                _categoryError!,
                key: const Key('lost_report_category_error'),
                style: const TextStyle(color: Colors.red, fontSize: 12),
              ),
            ],
            const SizedBox(height: 24),
            const Divider(color: _border),
            const SizedBox(height: 20),
            const Text(
              'Item Description Form',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('lost_report_title'),
              controller: _titleCtrl,
              textInputAction: TextInputAction.next,
              decoration: _fieldDecoration(
                'Describe Item Headline',
                hint: 'e.g. Silver iPad 10th Gen in dark green folio case with pencil loop',
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Enter a title'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('lost_report_description'),
              controller: _descriptionCtrl,
              maxLines: 4,
              decoration: _fieldDecoration(
                'Item Description',
                hint: 'Include brand, model, color, and distinguishing marks.',
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Enter a description'
                  : null,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _makeCtrl,
                    decoration: _fieldDecoration(
                      'Make / Brand / Label',
                      hint: 'Apple, Patagonia, Hydro Flask',
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _color,
                    isExpanded: true,
                    decoration: _fieldDecoration('Dominant Color'),
                    items: <DropdownMenuItem<String>>[
                      const DropdownMenuItem<String>(
                        value: null,
                        child: Text('Select a color'),
                      ),
                      ..._dominantColors.map(
                        (color) => DropdownMenuItem<String>(
                          value: color,
                          child: Text(color),
                        ),
                      ),
                    ],
                    onChanged: (value) => setState(() => _color = value),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _categoryCard(_CategoryOption option) {
    final selected = _category == option.value;
    return InkWell(
      key: option.value == 'Other'
          ? const Key('lost_report_category_other')
          : ValueKey<String>('lost_report_category_${option.value}'),
      onTap: () => _selectCategory(option.value),
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? _lightBlue : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? _blue : _border,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: selected ? _blue : const Color(0xFFF3F4F6),
              child: Icon(
                option.icon,
                size: 18,
                color: selected ? Colors.white : _muted,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: selected ? _blue : _ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    option.examples,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10, color: _muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _locationStep() {
    return Form(
      key: _stepKeys[1],
      child: _sectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Location & Timing',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Tell us where and when you last saw the item.',
              style: TextStyle(fontSize: 13, color: _muted),
            ),
            const SizedBox(height: 20),
            TextFormField(
              key: const Key('lost_report_location'),
              controller: _locationCtrl,
              decoration: _fieldDecoration(
                'Location',
                hint: 'Library, Level 2, near the entrance',
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Enter a location'
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('lost_report_date'),
              controller: _dateCtrl,
              keyboardType: TextInputType.datetime,
              decoration: _fieldDecoration(
                'Date lost (YYYY-MM-DD)',
                hint: 'YYYY-MM-DD',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.calendar_today, size: 18),
                  tooltip: 'Pick date',
                  onPressed: _pickDate,
                ),
              ),
              validator: (value) {
                final text = value?.trim() ?? '';
                if (text.isEmpty) return 'Enter the date lost';
                final parsed = DateTime.tryParse(text);
                if (parsed == null) {
                  return 'Enter a valid date (YYYY-MM-DD)';
                }
                final now = DateTime.now();
                final today = DateTime(now.year, now.month, now.day);
                if (DateTime(
                  parsed.year,
                  parsed.month,
                  parsed.day,
                ).isAfter(today)) {
                  return 'Date lost cannot be in the future';
                }
                return null;
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _proofStep() {
    return Form(
      key: _stepKeys[2],
      child: _sectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Proof & Photos',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Optional, but photos make the item easier to recognize.',
              style: TextStyle(fontSize: 13, color: _muted),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Column(
                children: [
                  if (_photoBytes != null) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(
                        _photoBytes!,
                        width: double.infinity,
                        height: 220,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _photoName ?? 'Selected photo',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: _ink),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() {
                            _photoBytes = null;
                            _photoName = null;
                          }),
                          icon: const Icon(Icons.delete_outline, size: 18),
                          label: const Text('Remove'),
                        ),
                      ],
                    ),
                  ] else ...[
                    Icon(Icons.add_photo_alternate, size: 40, color: _blue),
                    const SizedBox(height: 12),
                    const Text(
                      'Add a photo',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  const Text(
                    'Optional · JPG, PNG or WEBP up to 5 MB',
                    style: TextStyle(fontSize: 12, color: _muted),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.tonalIcon(
                    onPressed: _openUploadPic,
                    icon: const Icon(Icons.upload, size: 18),
                    label: Text(
                      _photoBytes == null ? 'Choose image' : 'Replace image',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _verificationStep() {
    return Form(
      key: _stepKeys[3],
      child: _sectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Verification',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Review the details before submitting your report.',
              style: TextStyle(fontSize: 13, color: _muted),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFAFAFA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _summaryRow('Headline', _titleCtrl.text),
                  _summaryRow('Description', _descriptionCtrl.text),
                  _summaryRow('Category', _category ?? '-'),
                  _summaryRow('Date lost', _dateCtrl.text),
                  _summaryRow('Location', _locationCtrl.text),
                  _summaryRow('Photo', _photoName ?? '-'),
                  _summaryRow('Status', 'Open'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            FormField<bool>(
              initialValue: _confirmed,
              validator: (value) =>
                  value == true ? null : 'Confirm the details are accurate',
              builder: (field) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _confirmed,
                      onChanged: (value) {
                        final checked = value ?? false;
                        setState(() => _confirmed = checked);
                        field.didChange(checked);
                      },
                      title: const Text(
                        'I confirm this information is accurate.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                  if (field.hasError)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: Text(
                        field.errorText!,
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: _muted),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '-' : value,
              style: const TextStyle(
                fontSize: 13,
                color: _ink,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _footer() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton.icon(
          onPressed: _saveDraft,
          icon: const Icon(Icons.save_outlined, size: 18),
          label: const Text('Save Draft'),
        ),
        const SizedBox(width: 8),
        if (_currentStep > 0) ...[
          TextButton(onPressed: _back, child: const Text('Back')),
          const SizedBox(width: 8),
        ],
        FilledButton(
          key: Key(
            _currentStep == 3 ? 'submit_report_button' : 'continue_button',
          ),
          onPressed: _next,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_currentStep == 3 ? 'Submit report' : 'Continue'),
              const SizedBox(width: 8),
              Icon(
                _currentStep == 3 ? Icons.check : Icons.arrow_forward,
                size: 16,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AccessDeniedPage extends StatelessWidget {
  const AccessDeniedPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Access denied')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 52, color: Color(0xFF9CA3AF)),
            SizedBox(height: 12),
            Text(
              'Access denied',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 6),
            Text('Your account does not have permission to view this page.'),
          ],
        ),
      ),
    ),
  );
}

class StaffReviewPage extends StatefulWidget {
  const StaffReviewPage({super.key});

  @override
  State<StaffReviewPage> createState() => _StaffReviewPageState();
}

class _StaffReviewPageState extends State<StaffReviewPage> {
  late Future<_ReviewQueues> _queues;

  @override
  void initState() {
    super.initState();
    _queues = AuthService.canReview
        ? _loadQueues()
        : Future.value(const _ReviewQueues([], []));
  }

  Future<_ReviewQueues> _loadQueues() async {
    final reports = await LostReportRepository.allForStaffReview();
    final claims = await LostReportClaimRepository.allForStaffReview();
    return _ReviewQueues(reports, claims);
  }

  Future<void> _updateReport(String id, String status) async {
    try {
      await LostReportRepository.review(id, status);
      if (mounted) {
        setState(() {
          _queues = _loadQueues();
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update report: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  Future<void> _editReport(LostReport report) async {
    final titleController = TextEditingController(text: report.title);
    final descriptionController = TextEditingController(
      text: report.description,
    );
    final locationController = TextEditingController(text: report.location);
    String category = report.category;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Edit report'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('edit_report_title'),
                  controller: titleController,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('edit_report_description'),
                  controller: descriptionController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: lostReportCategories.contains(category)
                      ? category
                      : 'Other',
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: lostReportCategories
                      .map(
                        (value) =>
                            DropdownMenuItem(value: value, child: Text(value)),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) category = value;
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('edit_report_location'),
                  controller: locationController,
                  decoration: const InputDecoration(labelText: 'Location'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save changes'),
          ),
        ],
      ),
    );

    final editedTitle = titleController.text;
    final editedDescription = descriptionController.text;
    final editedLocation = locationController.text;
    titleController.dispose();
    descriptionController.dispose();
    locationController.dispose();
    if (confirmed != true) return;

    try {
      await LostReportRepository.edit(
        reportId: report.id,
        title: editedTitle,
        description: editedDescription,
        category: category,
        dateLost: report.dateLost,
        location: editedLocation,
      );
      if (mounted) {
        setState(() {
          _queues = _loadQueues();
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not edit report: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  Future<void> _removeReport(LostReport report) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove report?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This will remove "${report.title}" from listings.'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('remove_report_reason'),
              controller: reasonController,
              decoration: const InputDecoration(labelText: 'Reason (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm_remove_report'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    final reason = reasonController.text;
    reasonController.dispose();
    if (confirmed != true) return;

    try {
      await LostReportRepository.remove(reportId: report.id, reason: reason);
      if (mounted) {
        setState(() {
        _queues = _loadQueues();
      });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report removed and recorded.')),
        );
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove report: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  Future<void> _updateClaim(String id, String status) async {
    try {
      await LostReportClaimRepository.review(id, status);
      if (mounted) {
        setState(() {
          _queues = _loadQueues();
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update claim: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.canReview) return const AccessDeniedPage();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          title: const Text('Staff review'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Reports'),
              Tab(text: 'Claims'),
            ],
          ),
        ),
        body: FutureBuilder<_ReviewQueues>(
          future: _queues,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              if (snapshot.error is AccessDeniedException) {
                return const AccessDeniedPage();
              }
              return Center(
                child: Text('Could not load review queue: ${snapshot.error}'),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final reports = snapshot.data!.reports;
            final claims = snapshot.data!.claims;
            return TabBarView(
              children: [
                reports.isEmpty
                    ? const _EmptyReviewQueue(label: 'No reports to review.')
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final report in reports)
                            Card(
                              child: ListTile(
                                title: Text(report.title),
                                subtitle: Text(
                                  '${report.category} · ${report.location}\n'
                                  '${report.description}\n'
                                  'Reported by ${report.ownerEmail}\n'
                                  'Lost: ${formatReportDate(report.dateLost)} · '
                                  'Submitted: ${formatReportDate(report.createdAt)} · '
                                  'ID: ${report.id}',
                                ),
                                isThreeLine: false,
                                trailing: PopupMenuButton<String>(
                                  key: Key('report_actions_${report.id}'),
                                  tooltip: 'Report actions',
                                  onSelected: (action) {
                                    if (action == 'Edit') {
                                      _editReport(report);
                                    } else if (action == 'Remove') {
                                      _removeReport(report);
                                    } else {
                                      _updateReport(report.id, action);
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'Under Review',
                                      child: Text('Under review'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Resolved',
                                      child: Text('Resolve'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Rejected',
                                      child: Text('Reject'),
                                    ),
                                    PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'Edit',
                                      child: Text('Edit report'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Remove',
                                      child: Text('Remove report'),
                                    ),
                                  ],
                                  child: Chip(label: Text(report.status)),
                                ),
                              ),
                            ),
                        ],
                      ),
                claims.isEmpty
                    ? const _EmptyReviewQueue(label: 'No claims to review.')
                    : ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          for (final claim in claims)
                            Card(
                              child: ListTile(
                                title: Text(
                                  'Claim for report ${claim.reportId}',
                                ),
                                subtitle: Text(
                                  '${claim.details}\n'
                                  'Submitted by ${claim.claimantEmail}',
                                ),
                                isThreeLine: true,
                                trailing: PopupMenuButton<String>(
                                  tooltip: 'Update claim status',
                                  onSelected: (status) =>
                                      _updateClaim(claim.id, status),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'Approved',
                                      child: Text('Approve'),
                                    ),
                                    PopupMenuItem(
                                      value: 'Rejected',
                                      child: Text('Reject'),
                                    ),
                                  ],
                                  child: Chip(label: Text(claim.status)),
                                ),
                              ),
                            ),
                        ],
                      ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReviewQueues {
  const _ReviewQueues(this.reports, this.claims);

  final List<LostReport> reports;
  final List<LostReportClaim> claims;
}

class BrowseItemsPage extends StatefulWidget {
  const BrowseItemsPage({super.key});

  @override
  State<BrowseItemsPage> createState() => _BrowseItemsPageState();
}

class _BrowseItemsPageState extends State<BrowseItemsPage> {
  final _searchController = TextEditingController();
  final _locationController = TextEditingController();
  final _dateController = TextEditingController();
  late Future<List<LostReport>> _listings;
  String _keyword = '';
  String? _category;
  DateTime? _date;
  String _location = '';
  String _reportType = 'All';

  @override
  void initState() {
    super.initState();
    _listings = LostReportRepository.allListings();
    LostReportRepository.revision.addListener(_handleReportsChanged);
  }

  void _handleReportsChanged() {
    if (mounted) {
      setState(() {
        _listings = LostReportRepository.allListings();
      });
    }
  }

  Future<void> _refreshListings() async {
    setState(() {
      _listings = LostReportRepository.allListings();
    });
  }

  Widget _listingCard(BuildContext context, LostReport report) {
    final isOwner = isOwnReport(report);
    return AppListingCard(
      title: report.title,
      description: report.description,
      category: report.category,
      location: report.location,
      dateLabel: formatReportDate(report.dateLost),
      typeLabel: report.typeLabel,
      status: report.status,
      isFound: report.isFound,
      photoBytes: report.photoBytes,
      actionLabel: isOwner ? 'View details' : 'Claim item',
      onAction: isOwner
          ? () => showReportDetailSheet(
              context,
              report,
              onChanged: _refreshListings,
            )
          : () => showClaimDialog(context, report),
      onTap: isOwner
          ? () => showReportDetailSheet(
              context,
              report,
              onChanged: _refreshListings,
            )
          : () => showClaimDialog(context, report),
    );
  }

  @override
  void dispose() {
    LostReportRepository.revision.removeListener(_handleReportsChanged);
    _searchController.dispose();
    _locationController.dispose();
    _dateController.dispose();
    super.dispose();
  }

  List<LostReport> _matchingListings(List<LostReport> listings) {
    final keyword = _keyword.trim().toLowerCase();
    return listings
        .where(
          (report) =>
              (keyword.isEmpty ||
                  report.title.toLowerCase().contains(keyword) ||
                  report.description.toLowerCase().contains(keyword)) &&
              (_category == null || report.category == _category) &&
              (_date == null ||
                  (report.dateLost.year == _date!.year &&
                      report.dateLost.month == _date!.month &&
                      report.dateLost.day == _date!.day)) &&
              (_location.trim().isEmpty ||
                  report.location.toLowerCase().contains(
                    _location.trim().toLowerCase(),
                  )) &&
              (_reportType == 'All' ||
                  report.type.toLowerCase() == _reportType.toLowerCase()),
        )
        .toList(growable: false);
  }

  bool get _hasActiveFilters =>
      _keyword.trim().isNotEmpty ||
      _category != null ||
      _date != null ||
      _location.trim().isNotEmpty ||
      _reportType != 'All';

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _locationController.clear();
      _dateController.clear();
      _keyword = '';
      _category = null;
      _date = null;
      _location = '';
      _reportType = 'All';
    });
  }

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: DateTime(2000),
      lastDate: today,
      helpText: 'Filter by date lost',
    );
    if (selected != null && mounted) {
      setState(() {
        _date = selected;
        _dateController.text = formatReportDate(selected);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (AuthService.currentUser == null || LostReportSession.email == null) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: Column(
          children: [
            const CampusHeader(activeItem: 'Browse Items'),
            const Expanded(
              child: Center(child: Text('Please log in to browse listings.')),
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
            activeItem: 'Browse Items',
            onPostLostItem: () => Navigator.of(context).pushNamed('/report'),
            onSearch: (query) =>
                Navigator.of(context).pushNamed('/search', arguments: query),
          ),
          Expanded(
            child: FutureBuilder<List<LostReport>>(
              future: _listings,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load listings: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final listings = _matchingListings(snapshot.data!);
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppPageHeader(
                            eyebrow: 'ITEM DIRECTORY',
                            title: 'Browse lost items',
                            subtitle: 'Search the campus catalogue and claim items that belong to you.',
                            actions: _hasActiveFilters
                                ? <Widget>[
                                    OutlinedButton.icon(
                                      key: const Key('listing-clear-filters'),
                                      onPressed: _clearFilters,
                                      icon: const Icon(
                                        Icons.clear_all,
                                        size: 16,
                                      ),
                                      label: const Text('Clear all'),
                                    ),
                                  ]
                                : const <Widget>[],
                          ),
                          const SizedBox(height: AppSpace.xl),
                          Container(
                            padding: const EdgeInsets.all(AppSpace.lg),
                            decoration: AppStyle.card(elevated: false),
                            child: TextField(
                              key: const Key('listing-search'),
                              controller: _searchController,
                              decoration: AppStyle.field(
                                'Search listings',
                                hint: 'Search by title or description',
                                prefixIcon: const Icon(Icons.search, size: 20),
                              ),
                              textInputAction: TextInputAction.search,
                              onChanged: (value) =>
                                  setState(() => _keyword = value),
                              onSubmitted: (value) =>
                                  setState(() => _keyword = value),
                            ),
                          ),
                          const SizedBox(height: AppSpace.lg),
                          Container(
                            padding: const EdgeInsets.all(AppSpace.lg),
                            decoration: AppStyle.card(elevated: false),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final width = constraints.maxWidth > 680
                                    ? (constraints.maxWidth - 16) / 2
                                    : constraints.maxWidth;
                                return Wrap(
                                  spacing: 16,
                                  runSpacing: 12,
                                  children: [
                                    SizedBox(
                                      width: width,
                                      child: DropdownButtonFormField<String>(
                                        key: const Key(
                                          'listing-category-filter',
                                        ),
                                        initialValue: _category,
                                        decoration: _fieldDecoration(
                                          'Category',
                                        ),
                                        items: [
                                          const DropdownMenuItem<String>(
                                            value: null,
                                            child: Text('All categories'),
                                          ),
                                          for (final category
                                              in lostReportCategories)
                                            DropdownMenuItem<String>(
                                              value: category,
                                              child: Text(category),
                                            ),
                                        ],
                                        onChanged: (value) =>
                                            setState(() => _category = value),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: TextField(
                                        key: const Key('listing-date-filter'),
                                        controller: _dateController,
                                        readOnly: true,
                                        onTap: _selectDate,
                                        decoration: _fieldDecoration(
                                          'Date lost',
                                          hint: 'Any date',
                                          suffixIcon: const Icon(
                                            Icons.calendar_today,
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: TextField(
                                        key: const Key(
                                          'listing-location-filter',
                                        ),
                                        controller: _locationController,
                                        decoration: _fieldDecoration(
                                          'Location',
                                          hint: 'Filter by location',
                                        ),
                                        onChanged: (value) =>
                                            setState(() => _location = value),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: DropdownButtonFormField<String>(
                                        key: const Key('listing-type-filter'),
                                        initialValue: _reportType,
                                        decoration: _fieldDecoration('Type'),
                                        items: const [
                                          DropdownMenuItem(
                                            value: 'All',
                                            child: Text('All types'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'Lost',
                                            child: Text('Lost'),
                                          ),
                                          DropdownMenuItem(
                                            value: 'Found',
                                            child: Text('Found'),
                                          ),
                                        ],
                                        onChanged: (value) {
                                          if (value != null) {
                                            setState(() => _reportType = value);
                                          }
                                        },
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: AppSpace.md),
                          if (listings.isEmpty)
                            AppEmptyState(
                              key: const Key('listing-empty-state'),
                              icon: Icons.search_off_rounded,
                              title: !_hasActiveFilters
                                  ? 'No listings available.'
                                  : 'No listings match your search and filters.',
                              message: 'Try another keyword or clear the filters to see all campus items.',
                              action: _hasActiveFilters
                                  ? OutlinedButton.icon(
                                      onPressed: _clearFilters,
                                      icon: const Icon(Icons.clear_all),
                                      label: const Text('Clear all'),
                                    )
                                  : null,
                            )
                          else
                            for (final report in listings) ...[
                              _listingCard(context, report),
                              const SizedBox(height: AppSpace.md),
                            ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyReviewQueue extends StatelessWidget {
  const _EmptyReviewQueue({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpace.xl),
    child: AppEmptyState(
      icon: Icons.inbox_outlined,
      title: label,
      message: 'New submissions will appear here automatically.',
    ),
  );
}

class RoleManagementPage extends StatefulWidget {
  const RoleManagementPage({super.key});

  @override
  State<RoleManagementPage> createState() => _RoleManagementPageState();
}

class _RoleManagementPageState extends State<RoleManagementPage> {
  late Future<List<UserRecord>> _users;

  @override
  void initState() {
    super.initState();
    _users = AuthService.canManageRoles
        ? AuthService.allUsers()
        : Future.value(const <UserRecord>[]);
  }

  Future<void> _updateRole(String userId, UserRole role) async {
    try {
      await AuthService.updateRole(userId, role);
      if (mounted) {
        final users = AuthService.allUsers();
        setState(() {
          _users = users;
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update role: ${error.message}')),
        );
      }
    } on AccessDeniedException {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Access denied')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.canManageRoles) return const AccessDeniedPage();

    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Manage user roles')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(
              AppSpace.xl,
              AppSpace.xl,
              AppSpace.xl,
              AppSpace.md,
            ),
            color: AppColors.surface,
            child: const AppPageHeader(
              eyebrow: 'ADMINISTRATION',
              title: 'Manage user roles',
              subtitle:
                  'Assign access levels for every registered campus account.',
            ),
          ),
          Expanded(
            child: FutureBuilder<List<UserRecord>>(
              future: _users,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  if (snapshot.error is AccessDeniedException) {
                    return const AccessDeniedPage();
                  }
                  return Center(
                    child: Text('Could not load users: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final users = snapshot.data!;
                if (users.isEmpty) {
                  return const Center(child: Text('No registered users.'));
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(AppSpace.xl),
                  itemCount: users.length,
                  itemBuilder: (context, index) {
                    final user = users[index];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.md),
                      child: Container(
                        decoration: AppStyle.card(elevated: false),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.lg,
                            vertical: AppSpace.sm,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primarySoft,
                            foregroundColor: AppColors.primary,
                            child: Text(
                              user.name.isEmpty
                                  ? '?'
                                  : user.name[0].toUpperCase(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          title: Text(user.name, style: AppText.title),
                          subtitle: Text(user.email, style: AppText.muted),
                          trailing: DropdownButton<UserRole>(
                            value: user.role,
                            onChanged: (role) {
                              if (role != null) _updateRole(user.id, role);
                            },
                            items: [
                              for (final role in UserRole.values)
                                DropdownMenuItem(
                                  value: role,
                                  child: Text(role.label),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class MyReportsPage extends StatefulWidget {
  const MyReportsPage({super.key, this.newReport});

  final LostReport? newReport;

  @override
  State<MyReportsPage> createState() => _MyReportsPageState();
}

class _MyReportsPageState extends State<MyReportsPage> {
  late Future<List<LostReport>> _reports;
  late bool _showSuccessConfirmation;

  @override
  void initState() {
    super.initState();
    _showSuccessConfirmation = widget.newReport != null;
    final user = AuthService.currentUser;
    _reports = _loadReports(user?.id);
    LostReportRepository.revision.addListener(_handleReportsChanged);
  }

  void _handleReportsChanged() {
    final user = AuthService.currentUser;
    if (mounted) {
      setState(() {
        _reports = _loadReports(user?.id);
      });
    }
  }

  @override
  void dispose() {
    LostReportRepository.revision.removeListener(_handleReportsChanged);
    super.dispose();
  }

  Future<List<LostReport>> _loadReports(String? ownerId) async {
    if (ownerId == null) return const <LostReport>[];

    final reports = await LostReportRepository.reportsFor(ownerId);
    final newReport = widget.newReport;
    if (newReport == null || newReport.ownerId != ownerId) {
      return reports;
    }

    final withNewReport = reports
        .where((report) => report.id != newReport.id)
        .toList();
    withNewReport.insert(0, newReport);
    return List<LostReport>.unmodifiable(withNewReport);
  }

  Future<void> _refreshReports() async {
    final user = AuthService.currentUser;
    setState(() {
      _reports = _loadReports(user?.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (AuthService.currentUser == null || LostReportSession.email == null) {
      return Scaffold(
        backgroundColor: AppColors.canvas,
        body: Column(
          children: [
            const CampusHeader(activeItem: 'My Claims'),
            Expanded(
              child: Center(child: Text('Please log in to view your reports.')),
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
            activeItem: 'My Reports',
            onPostLostItem: () async {
              final messenger = ScaffoldMessenger.of(context);
              final submittedReport = await Navigator.push<LostReport>(
                context,
                MaterialPageRoute<LostReport>(
                  builder: (_) => const ReportLostPage(),
                ),
              );
              if (!mounted) return;
              await _refreshReports();
              if (!mounted) return;
              if (submittedReport != null) {
                setState(() => _showSuccessConfirmation = true);
                messenger.showSnackBar(
                  const SnackBar(
                    content: Text('Lost report submitted successfully.'),
                  ),
                );
              }
            },
            onBrowseItems: () => Navigator.of(context).pushNamed('/browse'),
            onSearch: (query) =>
                Navigator.of(context).pushNamed('/search', arguments: query),
          ),
          Expanded(
            child: FutureBuilder<List<LostReport>>(
              future: _reports,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load reports: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final reports = snapshot.data!;
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1000),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppPageHeader(
                            eyebrow: 'OVERVIEW',
                            title: 'My reports',
                            subtitle: 'Track every item you have reported and its current status.',
                            actions: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    Navigator.of(context).pushNamed('/browse'),
                                icon: const Icon(
                                  Icons.grid_view_outlined,
                                  size: 17,
                                ),
                                label: const Text('Browse items'),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.xl),
                          Wrap(
                            spacing: AppSpace.md,
                            runSpacing: AppSpace.md,
                            children: [
                              AppStatCard(
                                label: 'Total reports',
                                value: '${reports.length}',
                                icon: Icons.description_outlined,
                                color: AppColors.primaryBright,
                              ),
                              AppStatCard(
                                label: 'Open',
                                value:
                                    '${reports.where((r) => r.status == 'Open').length}',
                                icon: Icons.pending_actions_outlined,
                                color: AppColors.warning,
                                background: AppColors.warningSoft,
                              ),
                              AppStatCard(
                                label: 'Resolved',
                                value:
                                    '${reports.where((r) => r.status == 'Resolved').length}',
                                icon: Icons.check_circle_outline,
                                color: AppColors.success,
                                background: AppColors.successSoft,
                              ),
                            ],
                          ),
                          if (_showSuccessConfirmation) ...[
                            const SizedBox(height: 16),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFECFDF3),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFABEFC6),
                                ),
                              ),
                              child: const Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline,
                                    color: _success,
                                  ),
                                  SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Lost report submitted successfully.',
                                      style: TextStyle(
                                        color: Color(0xFF067647),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          if (AuthService.canReview ||
                              AuthService.canManageRoles) ...[
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                if (AuthService.canReview)
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        Navigator.of(context)
                                            .pushNamed('/staff'),
                                    icon: const Icon(Icons.fact_check_outlined),
                                    label: const Text(
                                      'Review reports & claims',
                                    ),
                                  ),
                                if (AuthService.canManageRoles)
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        Navigator.of(context)
                                            .pushNamed('/roles'),
                                    icon: const Icon(
                                      Icons.manage_accounts_outlined,
                                    ),
                                    label: const Text('Manage user roles'),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 20),
                          if (reports.isEmpty)
                            const AppEmptyState(
                              icon: Icons.inventory_2_outlined,
                              title: 'You have no reports yet.',
                              message: 'Report a lost item to start tracking it here.',
                            )
                          else
                            for (final report in reports) ...[
                              AppListingCard(
                                title: report.title,
                                description: report.description,
                                category: report.category,
                                location: report.location,
                                dateLabel: formatReportDate(report.dateLost),
                                typeLabel: report.typeLabel,
                                status: report.status,
                                isFound: report.isFound,
                                photoBytes: report.photoBytes,
                                actionLabel: 'View details',
                                onAction: () => showReportDetailSheet(
                                  context,
                                  report,
                                  onChanged: () {
                                    _refreshReports();
                                  },
                                ),
                                onTap: () => showReportDetailSheet(
                                  context,
                                  report,
                                  onChanged: () {
                                    _refreshReports();
                                  },
                                ),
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
          ),
        ],
      ),
    );
  }
}
