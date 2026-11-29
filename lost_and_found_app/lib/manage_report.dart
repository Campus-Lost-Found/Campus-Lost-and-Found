import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'claim_report.dart';
import 'lost_report.dart';
import 'upload_pic.dart';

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
                                  icon: const Icon(Icons.image_outlined,
                                      size: 18),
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

Future<bool> confirmCloseReport(
  BuildContext context,
  LostReport report,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const Key('close_report_dialog'),
      title: const Text('Close report?'),
      content: Text(
        '"${report.title}" will no longer appear in search results or Browse.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          key: const Key('close_report_confirm'),
          onPressed: () => Navigator.pop(dialogContext, true),
          icon: const Icon(Icons.close, size: 18),
          label: const Text('Close report'),
          style: AppStyle.primaryButton(),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

Future<void> showReportDetailSheet(
  BuildContext context,
  LostReport report, {
  VoidCallback? onChanged,
}) async {
  final isOwner = isOwnReport(report);
  final isClosed = report.status == LostReportRepository.closedStatus;
  final messenger = ScaffoldMessenger.of(context);

  Future<void> editReport(BuildContext sheetContext) async {
    final updated = await showEditReportDialog(sheetContext, report);
    if (updated && sheetContext.mounted) {
      Navigator.pop(sheetContext);
      onChanged?.call();
    }
  }

  Future<void> closeReport(BuildContext sheetContext) async {
    final confirmed = await confirmCloseReport(sheetContext, report);
    if (!confirmed) return;
    try {
      await LostReportRepository.closeOwnReport(reportId: report.id);
      if (sheetContext.mounted) Navigator.pop(sheetContext);
      onChanged?.call();
      messenger.showSnackBar(
        const SnackBar(content: Text('Report closed successfully.')),
      );
    } on StateError catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not close report: ${error.message}')),
      );
    } on AccessDeniedException {
      messenger.showSnackBar(
        const SnackBar(content: Text('You can only close your own reports.')),
      );
    }
  }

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
                    color: isClosed
                        ? AppColors.muted
                        : report.status == 'Resolved'
                        ? AppColors.success
                        : AppColors.primary,
                    background: isClosed
                        ? AppColors.surfaceAlt
                        : report.status == 'Resolved'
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
              if (isOwner) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('report_detail_action'),
                    onPressed: () => editReport(sheetContext),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit report'),
                    style: AppStyle.primaryButton(),
                  ),
                ),
                if (!isClosed) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      key: const Key('manage_close_report'),
                      onPressed: () => closeReport(sheetContext),
                      icon: const Icon(Icons.close_outlined),
                      label: const Text('Close report'),
                    ),
                  ),
                ],
              ] else
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('report_detail_action'),
                    onPressed: () async {
                      final claimed = await showClaimDialog(
                        sheetContext,
                        report,
                      );
                      if (claimed != null && sheetContext.mounted) {
                        Navigator.pop(sheetContext);
                      }
                    },
                    icon: const Icon(Icons.app_registration_outlined),
                    label: const Text('Claim this item'),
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
