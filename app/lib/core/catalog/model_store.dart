import 'dart:convert';
import 'dart:io';

import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../platform/app_paths.dart';
import 'catalog.dart';

/// A GGUF file that exists on this device.
class InstalledModel {
  InstalledModel({
    required this.fileName,
    required this.displayName,
    required this.repoId,
    required this.quant,
    required this.bytes,
    required this.addedAt,
    this.architecture = '',
  });

  final String fileName;
  final String displayName;
  final String repoId;
  final String quant;
  final int bytes;
  final DateTime addedAt;
  final String architecture;

  File get file =>
      File('${AppPaths.modelsDir.path}${Platform.pathSeparator}$fileName');

  Map<String, Object?> toJson() => {
        'file': fileName,
        'name': displayName,
        'repo': repoId,
        'quant': quant,
        'bytes': bytes,
        'addedAt': addedAt.toIso8601String(),
        'arch': architecture,
      };

  factory InstalledModel.fromJson(Map<String, Object?> json) => InstalledModel(
        fileName: json['file'] as String? ?? '',
        displayName: json['name'] as String? ?? '',
        repoId: json['repo'] as String? ?? '',
        quant: json['quant'] as String? ?? 'GGUF',
        bytes: json['bytes'] as int? ?? 0,
        addedAt:
            DateTime.tryParse(json['addedAt'] as String? ?? '') ?? DateTime.now(),
        architecture: json['arch'] as String? ?? '',
      );
}

/// The on-disk model library (`models/index.json` + the folder itself).
///
/// The index is a cache: on startup we also scan the folder, so a user who
/// copies a `.gguf` in by hand still sees it.
class ModelStore extends ChangeNotifier {
  ModelStore();

  final List<InstalledModel> _models = [];
  final Map<String, PlanResult> _plans = {};

  List<InstalledModel> get models => List.unmodifiable(_models);

  bool get isEmpty => _models.isEmpty;

  InstalledModel? byPath(String path) {
    for (final m in _models) {
      if (m.file.path == path) return m;
    }
    return null;
  }

  PlanResult? planOf(InstalledModel model) => _plans[model.file.path];

  /// Computes (and caches) the placement plan for an installed model.
  Future<PlanResult> plan(
    InstalledModel model, {
    EngineConfig config = const EngineConfig(),
  }) async {
    final cached = _plans[model.file.path];
    if (cached != null) return cached;
    final result = await FastelEngine.plan(model.file.path, config: config);
    _plans[model.file.path] = result;
    notifyListeners();
    return result;
  }

  Future<void> load() async {
    _models.clear();
    final index = await _readIndex();
    final seen = <String>{};

    for (final m in index) {
      if (m.file.existsSync()) {
        _models.add(m);
        seen.add(m.fileName);
      }
    }

    // Adopt GGUF files that are not in the index yet.
    if (AppPaths.modelsDir.existsSync()) {
      for (final entity in AppPaths.modelsDir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.toLowerCase().endsWith('.gguf')) continue;
        if (seen.contains(name)) continue;
        final size = entity.lengthSync();
        _models.add(InstalledModel(
          fileName: name,
          displayName: _prettyName(name),
          repoId: '',
          quant: Fit.parseQuant(name),
          bytes: size,
          addedAt: entity.lastModifiedSync(),
        ));
      }
    }

    _models.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    notifyListeners();
    await _writeIndex();
  }

  Future<InstalledModel?> probe(InstalledModel model) async {
    try {
      final info = await FastelEngine.probe(model.file.path);
      final updated = InstalledModel(
        fileName: model.fileName,
        displayName: model.displayName,
        repoId: model.repoId,
        quant: model.quant,
        bytes: info.fileBytes > 0 ? info.fileBytes : model.bytes,
        addedAt: model.addedAt,
        architecture: info.arch,
      );
      final index = _models.indexWhere((m) => m.fileName == model.fileName);
      if (index >= 0) _models[index] = updated;
      await _writeIndex();
      notifyListeners();
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<void> add(InstalledModel model) async {
    _models.removeWhere((m) => m.fileName == model.fileName);
    _models.insert(0, model);
    _plans.remove(model.file.path);
    await _writeIndex();
    notifyListeners();
  }

  Future<void> remove(InstalledModel model) async {
    final file = model.file;
    if (file.existsSync()) {
      try {
        await file.delete();
      } on FileSystemException {
        // Fall through: the index is still cleaned up.
      }
    }
    _models.removeWhere((m) => m.fileName == model.fileName);
    _plans.remove(model.file.path);
    await _writeIndex();
    notifyListeners();
  }

  Future<List<InstalledModel>> scan() async {
    await load();
    return models;
  }

  Future<List<InstalledModel>> _readIndex() async {
    final file = AppPaths.modelIndexFile;
    if (!file.existsSync()) return const [];
    try {
      final raw = jsonDecode(await file.readAsString());
      if (raw is! List) return const [];
      return raw
          .whereType<Map<Object?, Object?>>()
          .map((m) => InstalledModel.fromJson(m.cast<String, Object?>()))
          .where((m) => m.fileName.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _writeIndex() async {
    try {
      await AppPaths.modelIndexFile.writeAsString(jsonEncode(
        _models.map((m) => m.toJson()).toList(growable: false),
      ));
    } on FileSystemException {
      // Best effort.
    }
  }

  static String _prettyName(String fileName) {
    var name = fileName;
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    return name.replaceAll('_', ' ');
  }
}
