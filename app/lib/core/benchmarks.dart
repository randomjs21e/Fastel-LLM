import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'platform/app_paths.dart';

/// One completed on-device benchmark run.
class BenchmarkRecord {
  const BenchmarkRecord({
    required this.modelName,
    required this.fileName,
    required this.decodeTps,
    required this.ttftMs,
    required this.prefillTps,
    required this.promptTokens,
    required this.generatedTokens,
    required this.peakRssBytes,
    required this.wsLimitBytes,
    required this.at,
  });

  final String modelName;
  final String fileName;
  final double decodeTps;
  final double ttftMs;
  final double prefillTps;
  final int promptTokens;
  final int generatedTokens;
  final int peakRssBytes;
  final int wsLimitBytes;
  final DateTime at;

  Map<String, Object?> toJson() => {
        'modelName': modelName,
        'fileName': fileName,
        'decodeTps': decodeTps,
        'ttftMs': ttftMs,
        'prefillTps': prefillTps,
        'promptTokens': promptTokens,
        'generatedTokens': generatedTokens,
        'peakRssBytes': peakRssBytes,
        'wsLimitBytes': wsLimitBytes,
        'at': at.toIso8601String(),
      };

  factory BenchmarkRecord.fromJson(Map<String, Object?> json) =>
      BenchmarkRecord(
        modelName: json['modelName'] as String? ?? 'Model',
        fileName: json['fileName'] as String? ?? '',
        decodeTps: (json['decodeTps'] as num?)?.toDouble() ?? 0,
        ttftMs: (json['ttftMs'] as num?)?.toDouble() ?? 0,
        prefillTps: (json['prefillTps'] as num?)?.toDouble() ?? 0,
        promptTokens: json['promptTokens'] as int? ?? 0,
        generatedTokens: json['generatedTokens'] as int? ?? 0,
        peakRssBytes: json['peakRssBytes'] as int? ?? 0,
        wsLimitBytes: json['wsLimitBytes'] as int? ?? 0,
        at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
      );
}

/// Persisted history of benchmark runs (newest first, capped at 30).
class BenchmarkStore extends ChangeNotifier {
  final List<BenchmarkRecord> _records = [];

  List<BenchmarkRecord> get records => List.unmodifiable(_records);

  Future<void> load() async {
    _records.clear();
    final file = AppPaths.benchmarksFile;
    if (!file.existsSync()) return;
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! List) return;
      for (final item in raw.whereType<Map<Object?, Object?>>()) {
        _records.add(BenchmarkRecord.fromJson(item.cast<String, Object?>()));
      }
    } catch (_) {
      // A corrupt history file must never block startup.
    }
    notifyListeners();
  }

  Future<void> add(BenchmarkRecord record) async {
    _records.insert(0, record);
    if (_records.length > 30) _records.removeRange(30, _records.length);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    _records.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    try {
      await AppPaths.benchmarksFile.writeAsString(
        jsonEncode(_records.map((r) => r.toJson()).toList(growable: false)),
      );
    } on FileSystemException {
      // Best effort.
    }
  }
}
