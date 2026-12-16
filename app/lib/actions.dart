import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:share_plus/share_plus.dart';

import 'gallery.dart';

Future<void> shareAssets(List<AssetEntity> items) async {
  final files = <XFile>[];
  for (final a in items) {
    final f = await a.file;
    if (f != null) files.add(XFile(f.path));
  }
  if (files.isNotEmpty) await Share.shareXFiles(files);
}

/// Confirms, then deletes. Returns the ids that were removed.
Future<Set<String>> confirmDelete(
    BuildContext context, List<AssetEntity> items) async {
  if (items.isEmpty) return {};
  final n = items.length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(n == 1 ? 'تمسح العنصر ده؟' : 'تمسح $n عناصر؟'),
      content: const Text('هيتمسح من الموبايل نهائيًا أو يروح سلة المحذوفات حسب جهازك.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('امسح'),
        ),
      ],
    ),
  );
  if (ok != true) return {};
  final done = await gallery.delete(items);
  if (context.mounted && done.isNotEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('اتمسح ${done.length}')),
    );
  }
  return done;
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '${d.inMinutes}:$s';
}

String formatBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  if (b < 1024 * 1024 * 1024) {
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(b / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
