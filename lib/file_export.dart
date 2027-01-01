// lib/file_export.dart
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Windows: save to a chosen place. Elsewhere: open the share sheet.
/// [files] maps file name to text. Returns false if the user cancels.
Future<bool> exportFiles(Map<String, String> files, {String? subject}) async {
  if (Platform.isWindows) {
    if (files.length == 1) {
      final file = files.entries.first;
      final saved = await FilePicker.saveFile(
          fileName: file.key, bytes: utf8.encode(file.value));
      return saved != null;
    }
    final chosen = await FilePicker.getDirectoryPath();
    if (chosen == null) return false;
    final stamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final folder = Directory('$chosen\\BadminCAB_Export_$stamp');
    await folder.create(recursive: true);
    for (final entry in files.entries) {
      await File('${folder.path}\\${entry.key}').writeAsString(entry.value);
    }
    return true;
  }

  final dir = await getTemporaryDirectory();
  final xFiles = <XFile>[];
  for (final entry in files.entries) {
    final file = File('${dir.path}/${entry.key}');
    await file.writeAsString(entry.value);
    xFiles.add(XFile(file.path));
  }
  await SharePlus.instance
      .share(ShareParams(files: xFiles, subject: subject));
  return true;
}
