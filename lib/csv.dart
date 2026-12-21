import 'dart:convert';
import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

import 'download.dart';

String _esc(Object? v) {
  final s = (v ?? '').toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n')) return '"${s.replaceAll('"', '""')}"';
  return s;
}

String toCsv(List<List<Object?>> rows) => rows.map((r) => r.map(_esc).join(',')).join('\r\n');

/// Excel (CSV) file: downloaded in the web version, shared on the phone.
Future<void> exportCsv(String fileName, List<List<Object?>> rows, {String? message}) async {
  final safe = fileName.replaceAll(RegExp(r'[^A-Za-z0-9 _.\-]'), '_');
  final bytes = Uint8List.fromList(utf8.encode('\uFEFF${toCsv(rows)}'));
  if (downloadBytes(bytes, safe, 'text/csv')) return;
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'text/csv', name: safe)],
    fileNameOverrides: [safe],
    text: message,
  ));
}

Future<void> shareText(String text) => SharePlus.instance.share(ShareParams(text: text));
