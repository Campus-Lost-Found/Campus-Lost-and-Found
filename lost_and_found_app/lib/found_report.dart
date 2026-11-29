import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:lost_and_found_app/upload_pic.dart';

import 'app_style.dart';
import 'firebase/auth_service.dart';
import 'lost_report.dart';

class FoundReport {
  const FoundReport({
    required this.title,
    required this.category,
    required this.location,
    required this.description,
    required this.foundDate,
    this.type = 'found',
  });

  final String title;
  final String category;
  final String location;
  final String description;
  final DateTime foundDate;
  final String type;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'category': category,
    'location': location,
    'description': description,
    'foundDate': foundDate.toIso8601String(),
    'type': type,
  };
}

class CreateFoundReportScreen extends StatefulWidget {
  const CreateFoundReportScreen({super.key, this.onSubmitReport});

  final Future<void> Function(LostReport report)? onSubmitReport;

  @override
  State<CreateFoundReportScreen> createState() =>
      _CreateFoundReportScreenState();
}

class _CreateFoundReportScreenState extends State<CreateFoundReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _descriptionController = TextEditingController();

  String _selectedCategory = lostReportCategories.first;
  DateTime _foundDate = DateTime.now();
  Uint8List? _photoBytes;
  String? _photoName;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _foundDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      helpText: 'Select date found',
    );
    if (picked != null && mounted) {
      setState(() => _foundDate = picked);
    }
  }

  Future<void> _pickPhoto() async {
    final uploaded = await Navigator.of(context).push<UploadedPhoto>(
      MaterialPageRoute<UploadedPhoto>(builder: (_) => const UploadPicPage()),
    );
    if (uploaded == null || !mounted) return;
    setState(() {
      _photoBytes = uploaded.bytes;
      _photoName = uploaded.name;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (AuthService.currentUser == null) {
      _showMessage('Please sign in before submitting a found report.');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final report = await LostReportRepository.add(
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim(),
        category: _selectedCategory,
        dateLost: _foundDate,
        location: _locationController.text.trim(),
        photoBytes: _photoBytes,
        photoName: _photoName,
        type: 'found',
      );
      await widget.onSubmitReport?.call(report);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Found report submitted!')));
      Navigator.pop(context, report);
    } on StateError catch (error) {
      _showMessage('Could not save report: ${error.message}');
    } on AccessDeniedException {
      _showMessage('Please sign in before submitting a found report.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Report a found item')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _formKey,
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: AppStyle.card(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: AppColors.successSoft,
                          child: Icon(
                            Icons.find_in_page_outlined,
                            color: AppColors.success,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Turn in a found item',
                                style: AppText.title,
                              ),
                              Text(
                                'Help it find its way back to the owner.',
                                style: AppText.muted,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextFormField(
                      controller: _titleController,
                      textInputAction: TextInputAction.next,
                      decoration: AppStyle.field(
                        'Item headline',
                        hint: 'e.g. Black water bottle',
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? 'Please enter an item title'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _selectedCategory,
                      decoration: AppStyle.field('Category'),
                      items: [
                        for (final category in lostReportCategories)
                          DropdownMenuItem<String>(
                            value: category,
                            child: Text(category),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setState(() => _selectedCategory = value);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _locationController,
                      decoration: AppStyle.field(
                        'Location found',
                        hint: 'e.g. Library, 2nd floor',
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? 'Please enter where the item was found'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    InkWell(
                      onTap: _pickDate,
                      borderRadius: BorderRadius.circular(10),
                      child: InputDecorator(
                        decoration: AppStyle.field(
                          'Date found',
                          suffixIcon: const Icon(
                            Icons.calendar_today,
                            size: 18,
                          ),
                        ),
                        child: Text(formatReportDate(_foundDate)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _descriptionController,
                      maxLines: 4,
                      decoration: AppStyle.field(
                        'Description',
                        hint: 'Colour, brand and distinguishing marks',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: AppStyle.card(
                        color: AppColors.surfaceAlt,
                        elevated: false,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_photoBytes != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                _photoBytes!,
                                height: 180,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          TextButton.icon(
                            onPressed: _pickPhoto,
                            icon: const Icon(
                              Icons.add_photo_alternate_outlined,
                            ),
                            label: Text(
                              _photoBytes == null
                                  ? 'Add a photo (optional)'
                                  : 'Replace photo',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    FilledButton.icon(
                      onPressed: _isSubmitting ? null : _submit,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(
                        _isSubmitting ? 'Submitting...' : 'Submit found report',
                      ),
                      style: AppStyle.primaryButton(color: AppColors.success),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
