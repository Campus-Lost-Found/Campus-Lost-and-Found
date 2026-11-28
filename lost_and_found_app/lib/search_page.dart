import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'claim_report.dart';
import 'lost_report.dart';

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.query = ''});

  final String query;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  late final TextEditingController _controller;
  late Future<List<LostReport>> _reports;
  String _keyword = '';
  String _type = 'All';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.query);
    _keyword = widget.query.trim().toLowerCase();
    _reports = LostReportRepository.allListings();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<LostReport> _matching(List<LostReport> reports) {
    return reports.where((report) {
      final matchesText =
          _keyword.isEmpty ||
          report.title.toLowerCase().contains(_keyword) ||
          report.description.toLowerCase().contains(_keyword) ||
          report.category.toLowerCase().contains(_keyword) ||
          report.location.toLowerCase().contains(_keyword);
      final matchesType =
          _type == 'All' || report.type.toLowerCase() == _type.toLowerCase();
      return matchesText && matchesType;
    }).toList();
  }

  void _openDetails(LostReport report) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppStyle.radius),
        ),
      ),
      builder: (sheetContext) => SafeArea(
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
                    child: Text(
                      report.title,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  AppStatusChip(
                    label: report.typeLabel,
                    color: report.isFound
                        ? AppColors.success
                        : AppColors.primary,
                    background: report.isFound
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
              Text(
                report.description,
                style: const TextStyle(fontSize: 14, color: AppColors.ink),
              ),
              const SizedBox(height: 16),
              _detailLine(Icons.category_outlined, report.category),
              _detailLine(Icons.place_outlined, report.location),
              _detailLine(
                Icons.event_outlined,
                '${report.typeLabel}: ${formatReportDate(report.dateLost)}',
              ),
              _detailLine(Icons.info_outline, 'Status: ${report.status}'),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    final claimed = await showClaimDialog(context, report);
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
      ),
    );
  }

  Widget _detailLine(IconData icon, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(value, style: const TextStyle(color: AppColors.ink)),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label) {
    final selected = _type == label;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _type = label),
      selectedColor: AppColors.primarySoft,
      showCheckmark: false,
      labelStyle: TextStyle(
        color: selected ? AppColors.primaryBright : AppColors.muted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(title: const Text('Search items')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: AppColors.surface,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Column(
              children: [
                TextField(
                  key: const Key('search-input'),
                  controller: _controller,
                  textInputAction: TextInputAction.search,
                  decoration: AppStyle.field(
                    'Search',
                    hint: 'Item, brand, colour or location',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _controller.clear();
                        setState(() => _keyword = '');
                      },
                    ),
                  ),
                  onChanged: (value) =>
                      setState(() => _keyword = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final type in <String>['All', 'Lost', 'Found'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _filterChip(type),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<List<LostReport>>(
              future: _reports,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load items: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final results = _matching(snapshot.data!);
                if (results.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpace.xl),
                    child: AppEmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'No matching items',
                      message: 'Try a different keyword or switch the item type filter.',
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.all(20),
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final report = results[index];
                    return AppListingCard(
                      key: ValueKey<String>('search_result_${report.id}'),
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
                      onAction: () => _openDetails(report),
                      onTap: () => _openDetails(report),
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
