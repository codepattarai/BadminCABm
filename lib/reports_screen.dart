// lib/reports_screen.dart
// BadminCAB v20.26.8 – Reports Screen
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'app_state.dart';
import 'app_theme.dart';
import 'report_manager.dart';
import 'csv_exporter.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _selectedDate = DateTime.now();

  final _courtHireController = TextEditingController(text: '0');
  final _shuttlesUsedController = TextEditingController(text: '0');
  final _otherExpensesController = TextEditingController(text: '0');
  final _casualChargeController = TextEditingController(text: '10');
  final _shuttleCostController = TextEditingController(text: '3');

  String _casualChargeType = 'fixed';
  bool _isLoading = false;

  final _reportManager = ReportManager();
  SessionReport? _report;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _isLoading = true);
    await _applyDate();
    await _loadReport();
  }

  String get _dateKey => DateFormat('yyyy-MM-dd').format(_selectedDate);

  /// Fills the fields with what was saved for the date, or the defaults.
  Future<void> _applyDate() async {
    await _reportManager.loadSettings();
    final s = _reportManager.settings;
    final saved = (await ReportManager.loadInputs())[_dateKey] ?? {};
    if (!mounted) return;
    _courtHireController.text = saved['courtHire'] ?? '0';
    _shuttlesUsedController.text = saved['shuttles'] ?? '0';
    _otherExpensesController.text = saved['other'] ?? '0';
    _shuttleCostController.text =
        saved['shuttleCost'] ?? s.shuttleCost.toString();
    _casualChargeController.text =
        saved['casualCharge'] ?? s.casualChargePerSession.toString();
    _casualChargeType = saved['chargeType'] ??
        (s.casualChargeType == CasualChargeType.fixed ? 'fixed' : 'split');
  }

  /// Called when the user changes a value.
  void _edited() {
    ReportManager.saveInputs(_dateKey, {
      'courtHire': _courtHireController.text,
      'shuttles': _shuttlesUsedController.text,
      'shuttleCost': _shuttleCostController.text,
      'other': _otherExpensesController.text,
      'casualCharge': _casualChargeController.text,
      'chargeType': _casualChargeType,
    });
    _loadReport(remember: true);
  }

  int _loadId = 0; // only the newest calculation may update the screen

  // No spinner here: replacing the page would drop the text field's focus.
  Future<void> _loadReport({bool remember = false}) async {
    final loadId = ++_loadId;
    final courtHire = double.tryParse(_courtHireController.text) ?? 0;
    final shuttlesUsed = int.tryParse(_shuttlesUsedController.text) ?? 0;
    final otherExpenses = double.tryParse(_otherExpensesController.text) ?? 0;
    final shuttleCost = double.tryParse(_shuttleCostController.text) ?? 3;
    final casualCharge = double.tryParse(_casualChargeController.text) ?? 10;

    final settings = ReportSettings(
      casualChargeType: _casualChargeType == 'fixed'
          ? CasualChargeType.fixed
          : CasualChargeType.split,
      casualChargePerSession: casualCharge,
      shuttleCost: shuttleCost,
      defaultCourtHire: 0.0,
    );
    // Only edits change the defaults for new dates.
    if (remember) {
      await _reportManager.saveSettings(settings);
    } else {
      _reportManager.useSettings(settings);
    }
    if (!mounted) return;

    final appState = Provider.of<AppState>(context, listen: false);
    final typeMap = {
      for (final p in appState.allPlayers) p.name: p.type.toLowerCase().trim(),
    };

    final report = await _reportManager.generateReport(
      date: _selectedDate,
      courtHire: courtHire,
      shuttleCount: shuttlesUsed,
      otherExpenses: otherExpenses,
      playerTypesByName: typeMap,
    );

    if (!mounted || loadId != _loadId) return;
    setState(() {
      _report = report;
      _isLoading = false;
    });
  }

  Future<void> _exportToCsv() async {
    if (_report == null) return;
    try {
      final csvString = _reportManager.generateCSV(_report!);
      await saveCsvReport(
        fileNamePrefix: 'BadminCAB_Report',
        date: _selectedDate,
        csvContent: csvString,
        shareSubject:
            'BadminCAB Report ${DateFormat('yyyy-MM-dd').format(_selectedDate)}',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Report exported'), backgroundColor: AppTheme.accent),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Error exporting: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final showNoData = (_report == null) ||
        (_report!.totalMatches == 0 && _report!.playerCosts.isEmpty);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session Report'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            onPressed: (_report != null && _report!.playerCosts.isNotEmpty)
                ? _exportToCsv
                : null,
            tooltip: 'Export CSV',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, box) {
                // Landscape tablets, TVs and desktop windows.
                final wide = box.maxWidth >= 700;
                const gap = SizedBox(height: 10);
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Date and statistics: one row wide, two rows narrow.
                      if (showNoData) ...[
                        _buildDateSelector(),
                        gap,
                        _buildNoDataCard(),
                      ] else ...[
                        if (wide)
                          Row(children: [
                            Expanded(flex: 2, child: _buildDateSelector()),
                            const SizedBox(width: 10),
                            Expanded(flex: 3, child: _buildStatsRow()),
                          ])
                        else ...[
                          _buildDateSelector(),
                          gap,
                          _buildStatsRow(),
                        ],
                        gap,
                        _buildInputSection(),
                        gap,
                        _buildFinancialSummary(),
                        gap,
                        _buildPlayerCosts(),
                      ],
                    ],
                  ),
                );
              },
            ),
    );
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );
    if (date != null) {
      _selectedDate = date;
      await _applyDate();
      await _loadReport();
    }
  }

  static const double _topHeight = 56;

  Widget _buildDateSelector() {
    return SizedBox(
      height: _topHeight,
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _pickDate,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              const Icon(Icons.calendar_today,
                  size: 20, color: AppTheme.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  DateFormat('EEE, d MMM yyyy').format(_selectedDate),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.arrow_drop_down),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildNoDataCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.info_outline, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(
              'No matches found for ${DateFormat('MMM d, yyyy').format(_selectedDate)}',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: (_) => _edited(),
    );
  }

  Widget _buildInputSection() {
    final fields = <Widget>[
      _field(_courtHireController, 'Court hire (\$)'),
      _field(_shuttlesUsedController, 'Shuttles used'),
      _field(_shuttleCostController, 'Per shuttle (\$)'),
      _field(_otherExpensesController, 'Other costs (\$)'),
      DropdownButtonFormField<String>(
        key: ValueKey(_casualChargeType),
        value: _casualChargeType,
        isExpanded: true,
        decoration:
            const InputDecoration(labelText: 'Casual charging', isDense: true),
        items: const [
          DropdownMenuItem(value: 'fixed', child: Text('Fixed')),
          DropdownMenuItem(value: 'split', child: Text('Split')),
        ],
        onChanged: (v) {
          if (v != null) {
            setState(() => _casualChargeType = v);
            _edited();
          }
        },
      ),
      _casualChargeType == 'fixed'
          ? _field(_casualChargeController, 'Casual fee (\$)')
          : const SizedBox.shrink(),
    ];

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Session Costs',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            LayoutBuilder(builder: (context, box) {
              // 6 in a row when there is room, else 3, or 2 on phones.
              final columns = box.maxWidth >= 850
                  ? 6
                  : (box.maxWidth >= 600 ? 3 : 2);
              final width = (box.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  for (final field in fields)
                    SizedBox(width: width, child: field),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsRow() {
    if (_report == null) return const SizedBox.shrink();
    final r = _report!;
    return Row(children: [
      _buildStatTile('Rounds', r.totalRounds, AppTheme.rep1),
      _buildStatTile('Matches', r.totalMatches, AppTheme.rep2),
      _buildStatTile('Players', r.totalPlayers, AppTheme.rep3),
      _buildStatTile('Shuttles', r.shuttlesUsed, AppTheme.rep4),
    ]);
  }

  Widget _buildStatTile(String label, int value, Color color) {
    // Dark text on the yellow tile keeps it readable.
    final text = color == AppTheme.rep4 ? Colors.black87 : Colors.white;
    return Expanded(
      child: Container(
        height: _topHeight,
        margin: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(10)),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('$value',
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.bold, color: text)),
          Text(label, style: TextStyle(fontSize: 11, color: text)),
        ]),
      ),
    );
  }

  Widget _buildFinancialSummary() {
    if (_report == null) return const SizedBox.shrink();
    final r = _report!;
    final casual = r.playerCosts.where((p) => p.type == 'casual').toList();
    final full = r.playerCosts.where((p) => p.type == 'full').toList();
    final casualTotal = casual.fold<double>(0, (s, p) => s + p.cost);
    final fullTotal = full.fold<double>(0, (s, p) => s + p.cost);
    String money(double v) => '\$${v.toStringAsFixed(2)}';

    final costs = Column(children: [
      _buildSummaryRow('Court Hire', money(r.courtHire)),
      _buildSummaryRow('Shuttles Cost', money(r.totalShuttleCost)),
      _buildSummaryRow('Other Expenses', money(r.otherExpenses)),
      _buildSummaryRow('Total Base Cost', money(r.totalBaseCost), bold: true),
    ]);
    final collected = Column(children: [
      _buildSummaryRow('Charge Model',
          r.chargeType == CasualChargeType.fixed ? 'Fixed' : 'Equal Split'),
      _buildSummaryRow('Casual (${casual.length})', money(casualTotal)),
      _buildSummaryRow('Full Members (${full.length})', money(fullTotal)),
      _buildSummaryRow('Total Collected', money(casualTotal + fullTotal),
          bold: true),
    ]);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.accent),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Financial Summary',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.accent)),
            const SizedBox(height: 6),
            LayoutBuilder(builder: (context, box) {
              if (box.maxWidth < 600) {
                return Column(
                    children: [costs, const Divider(height: 12), collected]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: costs),
                  const SizedBox(width: 32),
                  Expanded(child: collected),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(String label, String value,
      {bool bold = false, double fontSize = 14}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: bold
                      ? Theme.of(context).colorScheme.onSurface
                      : Theme.of(context).colorScheme.onSurface.withOpacity(0.6),
                  fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                  fontSize: fontSize)),
          Text(value,
              style: TextStyle(
                  color: bold ? AppTheme.accent2 : Theme.of(context).colorScheme.onSurface,
                  fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                  fontSize: fontSize)),
        ],
      ),
    );
  }

  Widget _buildPlayerCosts() {
    if (_report == null || _report!.playerCosts.isEmpty) {
      return const SizedBox.shrink();
    }
    final players = [..._report!.playerCosts]
      ..sort((a, b) => a.name.compareTo(b.name));
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Player Costs',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            LayoutBuilder(builder: (context, box) {
              final columns = (box.maxWidth / 300).floor().clamp(1, 3);
              final width = (box.maxWidth - 8 * (columns - 1)) / columns;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final p in players)
                    Container(
                      width: width,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: p.type == 'full'
                            ? (dark
                                ? const Color(0xFF1A2744)
                                : const Color(0xFFDAE3F3))
                            : (dark
                                ? const Color(0xFF1A2A20)
                                : const Color(0xFFD9E8DB)),
                      ),
                      child: Row(children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              Text(
                                '${p.type.toUpperCase()} · '
                                'Sessions: ${p.sessions} · '
                                'Shuttle: \$${p.shuttleShare.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('\$${p.cost.toStringAsFixed(2)}',
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.accent)),
                      ]),
                    ),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _courtHireController.dispose();
    _shuttlesUsedController.dispose();
    _otherExpensesController.dispose();
    _casualChargeController.dispose();
    _shuttleCostController.dispose();
    super.dispose();
  }
}