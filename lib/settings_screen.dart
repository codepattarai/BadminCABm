// lib/settings_screen.dart
// BadminCAB v20.26.8 – Settings Screen
//
// Card layout (top to bottom):
//   1. License Status   – compact single-line status + Manage License button
//   2. Match Settings   – court numbers, durations + Save Settings button
//   3. Display          – chip size slider + live chip previews
//   4. Controls         – Test Sound, Reset Rest Order, Delete History,
//                         Import Data, Export All Data

import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'app_state.dart';
import 'license_manager.dart';
import 'license_screen.dart';
import 'app_theme.dart';
import 'club_profile.dart';


// ── Controls menu actions ─────────────────────────────────────────────────
enum _SettingsAction {
  testSound,
  resetRestOrder,
  deleteHistory,
  importData,
  exportData,
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Match settings controllers
  final _courtNumbersController = TextEditingController();
  final _matchDurationController = TextEditingController();
  final _breakDurationController = TextEditingController();

  // License state
  final _lm = LicenseManager();
  bool _licLoading = true;
  String _licenseStatus = 'Checking...';
  IconData _licIcon = Icons.hourglass_top;
  Color _licIconColor = Colors.grey;

  // Display state
  double? _localScale;

  // Controls busy flags
  bool _exportBusy = false;
  bool _importBusy = false;

  // Known import filenames
  static const _knownFiles = {
    'players.csv': 'Player roster',
    'match_history.csv': 'Match history',
    'match_settings.csv': 'Match & timer settings',
    'report_settings.csv': 'Report / cost settings',
    'report_inputs.csv': 'Report inputs by date',
    'other_settings.csv': 'Other preferences',
  };

  @override
  void initState() {
    super.initState();
    final appState = Provider.of<AppState>(context, listen: false);
    _courtNumbersController.text = appState.courtNumbers;
    _matchDurationController.text = appState.matchDuration.toString();
    _breakDurationController.text = appState.breakDuration.toString();
    _loadLicenseInfo();
  }

  // ── License ──────────────────────────────────────────────────────────────

  Future<void> _loadLicenseInfo() async {
    await _lm.init();
    if (!mounted) return;
    setState(() {
      _licenseStatus = _lm.statusText;
      _licIcon = _lm.isPro
          ? Icons.verified
          : (_lm.isActive ? Icons.hourglass_top : Icons.lock_outline);
      _licIconColor = _lm.isPro
          ? Colors.green
          : (_lm.isActive ? Colors.orange : Colors.red);
      _licLoading = false;
    });
  }

  void _openLicenseManager() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const LicenseScreen()));
    _loadLicenseInfo();
  }

  // ── Export ───────────────────────────────────────────────────────────────

  Future<void> _exportData() async {
    if (_exportBusy) return;
    setState(() => _exportBusy = true);
    try {
      final appState = Provider.of<AppState>(context, listen: false);
      final files = await appState.exportAllData();
      final dir = await getApplicationDocumentsDirectory();
      final dateStr = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
      final exportDir = Directory('${dir.path}/BadminCAB_Export_$dateStr');
      await exportDir.create(recursive: true);
      final xFiles = <XFile>[];
      for (final entry in files.entries) {
        final file = File('${exportDir.path}/${entry.key}');
        await file.writeAsString(entry.value);
        xFiles.add(XFile(file.path));
      }
      await SharePlus.instance.share(ShareParams(
        files: xFiles,
        subject: 'BadminCAB Data Export $dateStr',
        text: 'BadminCAB full data export – ${xFiles.length} files',
      ));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Exported ${xFiles.length} file(s) successfully'),
          backgroundColor: AppTheme.accent,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Export failed: $e'), backgroundColor: AppTheme.danger));
      }
    } finally {
      if (mounted) setState(() => _exportBusy = false);
    }
  }

  // ── Import ───────────────────────────────────────────────────────────────

  String _normKey(String filename) {
    final lower = filename.toLowerCase();
    for (final key in _knownFiles.keys) {
      if (lower == key ||
          lower.endsWith('_$key') ||
          lower.endsWith('-$key')) return key;
    }
    return lower;
  }

  Future<void> _importData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Data'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'This will replace your current data with the selected CSV files.',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 12),
              Text(
                'Select one or more CSV files previously exported from BadminCAB:\n\n'
                '• players.csv\n'
                '• match_history.csv\n'
                '• match_settings.csv\n'
                '• report_settings.csv\n'
                '• report_inputs.csv\n'
                '• a .bcab club file (added as a new club)\n\n'
                'You can select multiple files at once.',
              ),
              SizedBox(height: 12),
              Text(
                'License data is never imported for security.',
                style: TextStyle(fontSize: 12, color: Colors.orange),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: Colors.white),
            child: const Text('Pick Files'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(type: FileType.any);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('File picker error: $e'),
            backgroundColor: AppTheme.danger));
      }
      return;
    }

    if (files.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('No files selected – import cancelled.'),
            backgroundColor: AppTheme.breakColor));
      }
      return;
    }

    final clubFiles =
        files.where((f) => f.name.toLowerCase().contains('.bcab')).toList();
    if (clubFiles.isNotEmpty) {
      await _importClubFiles(clubFiles);
      return;
    }

    final pickedNames = files.map((f) => f.name).toList();
    final recognized =
        pickedNames.where((n) => _knownFiles.containsKey(_normKey(n))).toList();
    final unrecognized =
        pickedNames.where((n) => !_knownFiles.containsKey(_normKey(n))).toList();

    if (recognized.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            'No recognised BadminCAB files selected.\n'
            'Expected: ${_knownFiles.keys.join(', ')}\n'
            'Got: ${pickedNames.join(', ')}',
          ),
          backgroundColor: AppTheme.danger,
          duration: const Duration(seconds: 6),
        ));
      }
      return;
    }

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Import'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('The following files will be imported:'),
              const SizedBox(height: 8),
              ...recognized.map((n) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(children: [
                      const Icon(Icons.check_circle,
                          color: Colors.green, size: 16),
                      const SizedBox(width: 6),
                      Expanded(
                          child:
                              Text('$n  –  ${_knownFiles[_normKey(n)]}')),
                    ]),
                  )),
              if (unrecognized.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('Skipped (not recognised):',
                    style: TextStyle(color: Colors.orange)),
                ...unrecognized.map((n) =>
                    Text('  • $n', style: const TextStyle(color: Colors.orange))),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
            child: const Text('Import Now'),
          ),
        ],
      ),
    );

    if (proceed != true || !mounted) return;
    setState(() => _importBusy = true);

    try {
      final importMap = <String, String>{};
      for (final file in files) {
        final normName = _normKey(file.name);
        if (!_knownFiles.containsKey(normName)) continue;
        var csvText =
            utf8.decode(await file.readAsBytes(), allowMalformed: true);
        if (csvText.startsWith('\uFEFF')) csvText = csvText.substring(1);
        importMap[normName] = csvText;
      }

      if (importMap.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Could not read any file content.'),
              backgroundColor: AppTheme.danger));
        }
        return;
      }

      final appState = Provider.of<AppState>(context, listen: false);
      final log = await appState.importAllData(importMap);

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import Complete'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: log
                  .map((l) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              l.contains('ERROR') ? Icons.error : Icons.check,
                              color: l.contains('ERROR')
                                  ? Colors.red
                                  : Colors.green,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(child: Text(l)),
                          ],
                        ),
                      ))
                  .toList(),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white),
              child: const Text('Done'),
            ),
          ],
        ),
      );

      if (mounted) {
        _courtNumbersController.text = appState.courtNumbers;
        _matchDurationController.text = appState.matchDuration.toString();
        _breakDurationController.text = appState.breakDuration.toString();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Import failed: $e'), backgroundColor: AppTheme.danger));
      }
    } finally {
      if (mounted) setState(() => _importBusy = false);
    }
  }

  Future<void> _importClubFiles(List<PlatformFile> files) async {
    final appState = Provider.of<AppState>(context, listen: false);
    String message;
    try {
      String? id;
      for (final file in files) {
        final bytes = await file.readAsBytes();
        if (!mounted) return;
        id = await ClubStore.importBytes(context, bytes) ?? id;
      }
      if (id == null) return;
      if (appState.isTimerRunning || appState.isInBreak) {
        message = 'Club imported. Stop the timer, then open it in Club Profiles.';
      } else {
        await ClubStore.open(appState, id);
        message = 'Club imported and opened.';
        if (mounted) {
          _courtNumbersController.text = appState.courtNumbers;
          _matchDurationController.text = appState.matchDuration.toString();
          _breakDurationController.text = appState.breakDuration.toString();
        }
      }
    } catch (e) {
      message = 'Import failed: $e';
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  void _showPrivacy() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: SelectableText(
            'Player names, match history, costs and club profiles stay on your '
            'device, unless you export or share them or Android backs them up '
            'to your Google account.\n\n'
            'To run the free trial, BadminCAB sends a scrambled (hashed) device '
            'identifier and the trial start time to our server, hosted by '
            'Cloudflare. Google Play handles payments.\n\n'
            'No ads, no analytics, and we do not sell data.\n\n'
            'Contact: codepattarai@gmail.com',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  // ── Delete history ────────────────────────────────────────────────────────

  Future<void> _confirmDeleteHistory(AppState appState) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete History'),
        content: const Text(
            'This will permanently delete all match history and reset the '
            'rest rotation. This cannot be undone.\n\nContinue?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.danger, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await appState.clearHistory();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('History deleted.'), backgroundColor: AppTheme.accent));
      }
    }
  }

  // ── Reset rest order ──────────────────────────────────────────────────────

  Future<void> _confirmResetRestOrder(AppState appState) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Rest Order'),
        content: const Text(
            'This resets only the player rest rotation order.\n'
            'Match history and round number are not affected.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Reset')),
        ],
      ),
    );
    if (ok == true) {
      appState.resetRestOrder();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Rest order reset.'), backgroundColor: AppTheme.accent));
      }
    }
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        elevation: 0,
        actions: [
          Consumer<AppState>(
            builder: (context, appState, _) => PopupMenuButton<_SettingsAction>(
              icon: const Icon(Icons.more_vert),
              color: Theme.of(context).cardTheme.color ?? Theme.of(context).colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Theme.of(context).dividerColor),
              ),
              onSelected: (action) {
                switch (action) {
                  case _SettingsAction.testSound:
                    appState.testBeep();
                    break;
                  case _SettingsAction.resetRestOrder:
                    _confirmResetRestOrder(appState);
                    break;
                  case _SettingsAction.deleteHistory:
                    _confirmDeleteHistory(appState);
                    break;
                  case _SettingsAction.importData:
                    _importData();
                    break;
                  case _SettingsAction.exportData:
                    _exportData();
                    break;
                }
              },
              itemBuilder: (_) => [
                _menuItem(_SettingsAction.testSound,
                    Icons.volume_up, 'Test Sound', AppTheme.primaryLight),
                _menuItem(_SettingsAction.resetRestOrder,
                    Icons.replay, 'Reset Rest Order', AppTheme.textMuted),
                const PopupMenuDivider(),
                _menuItem(_SettingsAction.importData,
                    Icons.download_for_offline, 'Import Data', AppTheme.accent),
                _menuItem(_SettingsAction.exportData,
                    Icons.upload_file, 'Export All Data', AppTheme.accent),
                const PopupMenuDivider(),
                _menuItem(_SettingsAction.deleteHistory,
                    Icons.delete_sweep, 'Delete History', AppTheme.danger),
              ],
            ),
          ),
        ],
      ),
      body: Consumer<AppState>(
        builder: (context, appState, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildLicenseCard(),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.groups),
                    title: const Text('Club Profiles'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () async {
                      await Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const ClubScreen()));
                      _courtNumbersController.text = appState.courtNumbers;
                      _matchDurationController.text =
                          appState.matchDuration.toString();
                      _breakDurationController.text =
                          appState.breakDuration.toString();
                    },
                  ),
                ),
                const SizedBox(height: 12),
                _buildMatchSettingsCard(appState),
                const SizedBox(height: 12),
                _buildDisplayCard(appState),
                TextButton(
                    onPressed: _showPrivacy,
                    child: const Text('Privacy Policy')),
                const SizedBox(height: 24),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Card 1: License Status ────────────────────────────────────────────────

  Widget _buildLicenseCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: _licLoading
            ? const Row(children: [
                SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Text('Checking license...'),
              ])
            : Row(
                children: [
                  Icon(_licIcon, color: _licIconColor, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_licenseStatus,
                        style: const TextStyle(fontSize: 13)),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _openLicenseManager,
                    icon: const Icon(Icons.vpn_key, size: 15),
                    label: const Text('Manage'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppTheme.primaryLight,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      textStyle: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ── Card 2: Match Settings ────────────────────────────────────────────────

  Widget _buildMatchSettingsCard(AppState appState) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Match Settings',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            TextField(
              controller: _courtNumbersController,
              decoration: const InputDecoration(
                labelText: 'Court Numbers',
                hintText: 'e.g., 1,2,3',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _matchDurationController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Match Duration (minutes)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _breakDurationController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Break Duration (seconds)',
                helperText: 'Time for players to check new assignments',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  appState.updateSettings(
                    courtNumbers: _courtNumbersController.text,
                    matchDuration: int.tryParse(_matchDurationController.text),
                    breakDuration: int.tryParse(_breakDurationController.text),
                  );
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Settings saved!'),
                      backgroundColor: AppTheme.accent));
                },
                icon: const Icon(Icons.save),
                label: const Text('Save Settings'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Card 3: Display ───────────────────────────────────────────────────────

  Widget _buildDisplayCard(AppState appState) {
    final scale = _localScale ?? appState.chipScale;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title row: "Display" on left, light-theme toggle on right
            Row(
              children: [
                const Text('Display',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const Spacer(),
                Icon(Icons.light_mode, size: 16, color: AppTheme.textMuted),
                const SizedBox(width: 4),
                const Text('Light Theme',
                    style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                const SizedBox(width: 2),
                Switch(
                  value: appState.isLightTheme,
                  activeColor: AppTheme.accent,
                  onChanged: (v) => appState.setLightTheme(v),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.text_increase,
                    color: AppTheme.primaryLight, size: 20),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Player Chip Size',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                Text('${scale.toStringAsFixed(2)}x',
                    style: const TextStyle(fontSize: 13, color: Colors.grey)),
              ],
            ),
            Slider(
              value: scale,
              min: 0.75,
              max: 1.60,
              divisions: 17,
              label: '${scale.toStringAsFixed(2)}x',
              onChanged: (v) => setState(() => _localScale = v),
              onChangeEnd: (v) {
                _localScale = null;
                appState.setChipScale(v);
              },
            ),
            const SizedBox(height: 4),
            const Text('Preview:',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _previewChip(
                    label: 'Paired - Playing',
                    icon: Icons.link,
                    bg: AppTheme.chipPlayBg,
                    border: AppTheme.chipPlayBorder),
                _previewChip(
                    label: 'Playing',
                    bg: AppTheme.chipPlayBg,
                    border: AppTheme.chipPlayBorder),
                _previewChip(
                    label: 'Paired - Resting',
                    icon: Icons.link,
                    bg: AppTheme.chipRestBg,
                    border: AppTheme.chipRestBorder),
                _previewChip(
                    label: 'Resting',
                    bg: AppTheme.chipRestBg,
                    border: AppTheme.chipRestBorder),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewChip({
    required String label,
    IconData? icon,
    required Color bg,
    required Color border,
  }) {
    return Chip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: Colors.black87),
            const SizedBox(width: 4),
          ],
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87)),
        ],
      ),
      backgroundColor: bg,
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: border, width: 1.2),
      ),
      elevation: 0,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    );
  }


  // ── Popup menu item helper ────────────────────────────────────────────────

  PopupMenuItem<_SettingsAction> _menuItem(
    _SettingsAction value,
    IconData icon,
    String label,
    Color iconColor,
  ) {
    return PopupMenuItem<_SettingsAction>(
      value: value,
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 20),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _courtNumbersController.dispose();
    _matchDurationController.dispose();
    _breakDurationController.dispose();
    super.dispose();
  }
}