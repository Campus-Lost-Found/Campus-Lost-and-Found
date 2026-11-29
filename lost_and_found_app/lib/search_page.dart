import 'package:material_ui/material_ui.dart';

import 'app_style.dart';
import 'lost_report.dart';
import 'manage_report.dart';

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
    LostReportRepository.revision.addListener(_handleReportsChanged);
  }

  void _handleReportsChanged() {
    if (mounted) {
      setState(() {
        _reports = LostReportRepository.allListings();
      });
    }
  }

  Future<void> _refreshReports() async {
    setState(() {
      _reports = LostReportRepository.allListings();
    });
  }

  @override
  void dispose() {
    LostReportRepository.revision.removeListener(_handleReportsChanged);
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
    showReportDetailSheet(
      context,
      report,
      onChanged: _refreshReports,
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
