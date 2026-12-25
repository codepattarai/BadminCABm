// lib/license_screen.dart
import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'app_state.dart';
import 'app_theme.dart';
import 'license_config.dart';
import 'license_manager.dart';

/// Shows the app during the trial or with Pro, otherwise the license page.
class LicenseGate extends StatefulWidget {
  final Widget child;
  const LicenseGate({super.key, required this.child});

  @override
  State<LicenseGate> createState() => _LicenseGateState();
}

class _LicenseGateState extends State<LicenseGate> with WidgetsBindingObserver {
  final _lm = LicenseManager();
  Timer? _timer;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lm.addListener(_evaluate);
    _lm.init().then((_) => _evaluate());
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      _lm.tick();
      _evaluate();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _lm.ready) {
      _lm.sync().then((_) => _evaluate());
    }
  }

  void _evaluate() {
    if (!mounted || !_lm.ready) return;
    final app = context.read<AppState>();
    var lock = !_lm.isActive;
    // Don't interrupt a match that is being timed.
    if (lock && !_locked && (app.isTimerRunning || app.isInBreak)) lock = false;
    setState(() => _locked = lock);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lm.removeListener(_evaluate);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_lm.ready) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _locked ? const LicenseScreen() : widget.child;
  }
}

class LicenseScreen extends StatefulWidget {
  const LicenseScreen({super.key});

  @override
  State<LicenseScreen> createState() => _LicenseScreenState();
}

class _LicenseScreenState extends State<LicenseScreen> {
  final _lm = LicenseManager();
  late Future<ProductDetails?> _offer;

  @override
  void initState() {
    super.initState();
    _offer = _lm.offer();
  }

  Future<void> _export() async {
    try {
      final files = await context.read<AppState>().exportAllData();
      final dir = await getTemporaryDirectory();
      final xFiles = <XFile>[];
      for (final entry in files.entries) {
        final file = File('${dir.path}/${entry.key}');
        await file.writeAsString(entry.value);
        xFiles.add(XFile(file.path));
      }
      await SharePlus.instance
          .share(ShareParams(files: xFiles, subject: 'BadminCAB data'));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('BadminCAB Pro')),
      body: ListenableBuilder(
        listenable: _lm,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(_lm.statusText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text(
              _lm.isPro
                  ? 'Thank you for supporting BadminCAB.'
                  : 'Unlock all features with a one-time purchase.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textMuted),
            ),
            const SizedBox(height: 24),
            if (!_lm.isPro) _buildBuy(),
            if (_lm.message != null) ...[
              const SizedBox(height: 12),
              Text(_lm.message!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 12),
            if (!_lm.isPro)
              TextButton(
                  onPressed: _lm.restore,
                  child: const Text('Restore purchase')),
            TextButton(onPressed: _export, child: const Text('Export my data')),
            if (kDebugMode && !_lm.isPro) ...[
              const Divider(height: 32),
              Text(_lm.debugOfferInfo, textAlign: TextAlign.center),
              OutlinedButton(
                  onPressed: _lm.debugUnlock,
                  child: const Text('TEST ONLY: simulate purchase')),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBuy() {
    return FutureBuilder<ProductDetails?>(
      future: _offer,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final product = snap.data;
        if (product == null) {
          return Column(children: [
            const Text(
              'Purchase is not available yet. Please try again later.',
              textAlign: TextAlign.center,
            ),
            TextButton(
                onPressed: () => setState(() => _offer = _lm.offer()),
                child: const Text('Try again')),
          ]);
        }
        final label = switch (product.id) {
          LicenseConfig.founderProduct => 'Founder offer',
          LicenseConfig.introProduct => 'Introductory offer until end of 2027',
          _ => 'Full price',
        };
        return Column(children: [
          Text(label, style: const TextStyle(color: AppTheme.accent2)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () => _lm.buy(product),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent2),
              child: Text('Unlock Pro – ${product.price}'),
            ),
          ),
        ]);
      },
    );
  }
}
