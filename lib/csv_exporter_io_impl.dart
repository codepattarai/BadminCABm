// lib/csv_exporter_io_impl.dart
import 'dart:io';
import 'package:intl/intl.dart';
import 'file_export.dart';

/// Saves the CSV on Windows, or opens the share sheet elsewhere.
Future<void> saveCsvReport({
  required String fileNamePrefix,
  required DateTime date,
  required String csvContent,
  required String shareSubject,
}) async {
  final dateStr = DateFormat('yyyyMMdd').format(date);
  // The marker at the start lets Excel read symbols correctly.
  final content = Platform.isWindows ? '\uFEFF$csvContent' : csvContent;
  await exportFiles({'${fileNamePrefix}_$dateStr.csv': content},
      subject: shareSubject);
}
