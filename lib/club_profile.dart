// lib/club_profile.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_state.dart';

/// The active club lives in the normal app storage. Each club also has a
/// snapshot here, which can be shared as a single .bcab (JSON) file.
class ClubStore {
  static Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  static const defaultId = 'default';
  static const _empty = {
    'players.csv': 'id,name,type,pairNum\n',
    'match_history.csv': 'round,timestamp,court,players,duration,status\n',
  };

  /// Loads all clubs, adding the Default profile (PIN 0000) if missing.
  static Future<Map<String, dynamic>> load() async {
    final Map<String, dynamic> m =
        jsonDecode((await _p).getString('clubs_v1') ?? '{}');
    if (!m.containsKey(defaultId)) {
      m[defaultId] = {
        'name': 'Default',
        'salt': defaultId,
        'pin': _hash(defaultId, '0000'),
        'data': _empty,
      };
      await _save(m);
    }
    // With no other club active, the current data belongs to Default.
    if (await activeId() == null) await _setActive(defaultId);
    return m;
  }

  static Future<void> _save(Map<String, dynamic> m) async =>
      (await _p).setString('clubs_v1', jsonEncode(m));
  static Future<String?> activeId() async => (await _p).getString('club_active');
  static Future<void> _setActive(String id) async =>
      (await _p).setString('club_active', id);

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<Map<String, String>> _data(AppState app) async =>
      (await app.exportAllData())..remove('other_settings.csv');

  static Future<void> snapshot(AppState app) async {
    final id = await activeId();
    final m = await load();
    if (id == null || m[id] == null) return;
    m[id]['data'] = await _data(app);
    await _save(m);
  }

  static Future<void> _apply(AppState app, Map<String, String> data) async {
    app.resetSession();
    // Older club files have no report inputs: start those empty.
    final log = await app.importAllData({
      'report_inputs.csv': 'date\n',
      ...data,
    });
    if (log.any((l) => l.contains('ERROR'))) throw Exception(log.join('\n'));
  }

  static Future<void> create(AppState app, String name, String pin) async {
    // Your first own club takes over the data in Default.
    // Later clubs start empty.
    final clubs = await load();
    final first = clubs.length == 1;
    if (!first) {
      await snapshot(app);
      await _apply(app, _empty);
    }
    final id = '${DateTime.now().millisecondsSinceEpoch}';
    final salt = '${Random.secure().nextInt(1 << 32)}';
    final m = await load();
    m[id] = {
      'name': name,
      'salt': salt,
      'pin': _hash(salt, pin),
      'data': await _data(app),
    };
    if (first) m[defaultId]['data'] = _empty;
    await _save(m);
    await _setActive(id);
  }

  static Future<void> open(AppState app, String id) async {
    await snapshot(app);
    final m = await load();
    await _apply(app, Map<String, String>.from(m[id]['data']));
    await _setActive(id);
  }

  static Future<void> delete(String id) async {
    final m = await load()..remove(id);
    await _save(m);
  }

  static Future<void> share(AppState app, String id) async {
    await snapshot(app);
    final club = (await load())[id];
    final name = '${club['name']}'.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_');
    final file = File('${(await getTemporaryDirectory()).path}/$name.bcab');
    await file.writeAsString(
        jsonEncode({'format': 'badmincab-club', 'version': 1, ...club}));
    await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
  }

  static Future<void> importFile(BuildContext context) async {
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    if (context.mounted) await importBytes(context, bytes);
  }

  /// Adds a club from a .bcab file. Returns its id, or null if cancelled.
  static Future<String?> importBytes(
      BuildContext context, List<int> bytes) async {
    final club = jsonDecode(utf8.decode(bytes));
    if (club is! Map || club['format'] != 'badmincab-club') {
      throw Exception('Not a BadminCAB club file');
    }
    if (!context.mounted) return null;
    final pin = await askPin(context, 'New PIN for ${club['name']}');
    if (pin == null) return null;
    final salt = '${Random.secure().nextInt(1 << 32)}';
    final m = await load();
    final id = '${DateTime.now().millisecondsSinceEpoch}';
    m[id] = {
      ...club,
      'salt': salt,
      'pin': _hash(salt, pin),
    };
    await _save(m);
    return id;
  }

  /// True if the right PIN is entered. Without [id], checks the active club
  /// and offers the Default profile if the PIN is wrong.
  static Future<bool> unlock(BuildContext context, [String? id]) async {
    final clubs = await load();
    final target = id ?? await activeId();
    final club = clubs[target] ?? clubs[defaultId];
    if (!context.mounted) return false;
    final hint = target == defaultId ? ' (0000)' : '';
    final pin = await askPin(context, 'PIN for ${club['name']}$hint');
    if (pin == null) return false;
    if (_hash(club['salt'], pin) == club['pin']) return true;
    if (!context.mounted) return false;
    if (id == null && target != defaultId) {
      await _offerDefault(context);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Wrong PIN')));
    }
    return false;
  }

  static Future<void> _offerDefault(BuildContext context) async {
    final app = context.read<AppState>();
    final busy = app.isTimerRunning || app.isInBreak;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Wrong PIN'),
        content: Text(busy
            ? 'Forgot it? Stop the timer first to switch to the Default profile.'
            : 'Forgot it? You can switch to the Default profile (PIN 0000). '
                "This club's data is kept."),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Close')),
          if (!busy)
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Switch to Default')),
        ],
      ),
    );
    if (yes == true) await open(app, defaultId);
  }
}

Future<String?> askText(BuildContext context, String title,
    {bool pin = false}) {
  var value = '';
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void done() {
        final v = value.trim();
        if (pin ? v.length == 4 : v.isNotEmpty) Navigator.pop(ctx, v);
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          autofocus: true,
          obscureText: pin,
          maxLength: pin ? 4 : 40,
          keyboardType: pin ? TextInputType.number : TextInputType.text,
          inputFormatters:
              pin ? [FilteringTextInputFormatter.digitsOnly] : null,
          onChanged: (v) => value = v,
          onSubmitted: (_) => done(),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel')),
          TextButton(onPressed: done, child: const Text('OK')),
        ],
      );
    },
  );
}

Future<String?> askPin(BuildContext context, String title) =>
    askText(context, title, pin: true);

class ClubScreen extends StatefulWidget {
  const ClubScreen({super.key});
  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  Map<String, dynamic> _clubs = {};
  String? _active;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final clubs = await ClubStore.load();
    final active = await ClubStore.activeId();
    if (mounted) {
      setState(() {
        _clubs = clubs;
        _active = active;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    _busy = false;
    await _reload();
  }

  Future<void> _create() async {
    final app = context.read<AppState>();
    final name = await askText(context, 'Club name');
    if (name == null || !mounted) return;
    final pin = await askPin(context, 'Choose a 4 digit PIN');
    if (pin == null || !mounted) return;
    if (await askPin(context, 'Enter the PIN again') != pin) {
      throw Exception('PINs did not match');
    }
    await ClubStore.create(app, name, pin);
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('Club Profiles'), actions: [
        IconButton(
          tooltip: 'Import club file',
          icon: const Icon(Icons.file_open),
          onPressed: () => _run(() => ClubStore.importFile(context)),
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _run(_create),
        icon: const Icon(Icons.add),
        label: const Text('New club'),
      ),
      body: ListView(
        children: [
          for (final e in _clubs.entries)
            ListTile(
              leading: Icon(e.key == _active
                  ? Icons.check_circle
                  : Icons.circle_outlined),
              title: Text(e.value['name']),
              subtitle: Text(e.key == _active ? 'Active' : 'Tap to open'),
              onTap: e.key == _active
                  ? null
                  : () => _run(() async {
                        if (await ClubStore.unlock(context, e.key)) {
                          await ClubStore.open(app, e.key);
                        }
                      }),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => _run(() async {
                  if (!await ClubStore.unlock(context, e.key)) return;
                  if (v == 'share') {
                    await ClubStore.share(app, e.key);
                  } else {
                    await ClubStore.delete(e.key);
                  }
                }),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                      value: 'share', child: Text('Share club file')),
                  if (e.key != _active && e.key != ClubStore.defaultId)
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
