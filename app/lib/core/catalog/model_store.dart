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
    this.dirPath,
  });

  final String fileName;
  final String displayName;
  final String repoId;
  final String quant;
  final int bytes;
  final DateTime addedAt;
  final String architecture;
  final String? dirPath;

  File get file => File(
    dirPath != null
        ? '$dirPath${Platform.pathSeparator}$fileName'
        : '${AppPaths.modelsDir.path}${Platform.pathSeparator}$fileName',
  );

  Map<String, Object?> toJson() => {
    'file': fileName,
    'name': displayName,
    'repo': repoId,
    'quant': quant,
    'bytes': bytes,
    'addedAt': addedAt.toIso8601String(),
    'arch': architecture,
    if (dirPath != null) 'dir': dirPath,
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
    dirPath: json['dir'] as String?,
  );
}

/// The on-disk model library (`models/index.json` + the folder itself).
///
/// The index is a cache: on startup we also scan the folder, so a user who
/// copies a `.gguf` in by hand still sees it.
class ModelStore extends ChangeNotifier {
  ModelStore();

  // ── New canonical lineup (2026-12-31) ────────────────────────────────────
  static const qwen30bA3bFile =
      'Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf';
  static const glm47FlashFile = 'GLM-4.7-Flash-UD-Q4_K_XL.gguf';
  static const qwen3Next80bFile =
      'Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf';
  static const gptOss120bFile = 'gpt-oss-120b-MXFP4.gguf';
  static const gemma4E2bFile = 'gemma-4-E2B-it-Q4_K_M.gguf';
  static const qwen25_7bFile = 'Qwen2.5-7B-Instruct-Q4_K_M.gguf';
  static const deepseekV41FlashFile =
      'DeepSeek-V4.1-Flash-1214-IQ1_S-00001-of-00005.gguf';

  /// MTP helper for Gemma 4 E2B — lives in the models folder but is NOT a
  /// loadable/catalog model, so the store never lists it as one.
  static const gemma4E2bMtpFile = 'mtp-gemma-4-E2B-it.gguf';

  static const Set<String> helperFiles = {gemma4E2bMtpFile};

  static bool isHelperFile(String fileName) {
    final lower = fileName.toLowerCase();
    return helperFiles.contains(fileName) ||
        lower.startsWith('mtp-') ||
        lower.endsWith('.part');
  }

  static bool isExperimentalModel(InstalledModel m) =>
      m.architecture == 'bailingmoe3' ||
      m.fileName.toLowerCase().startsWith('edge0');

  /// Clear, role-first labels so every model in the lineup is unmistakable in
  /// pickers, sidebars and benchmark history.
  static String canonicalName(String fileName, String fallback) {
    switch (fileName) {
      case qwen30bA3bFile:
        return 'Qwen3-30B-A3B (30B-A3B · Q4)';
      case glm47FlashFile:
        return 'GLM-4.7-Flash (31B · Q4)';
      case qwen3Next80bFile:
        return 'Qwen3-Next-80B-A3B (80B · Q2_K_XL)';
      case gptOss120bFile:
        return 'gpt-oss-120b (MoE · MXFP4)';
      case gemma4E2bFile:
        return 'Gemma 4 E2B-it (Telefon · 4B sinfi)';
      case qwen25_7bFile:
        return 'Qwen2.5-7B-Instruct (7B)';
      case deepseekV41FlashFile:
        return 'DeepSeek V4.1 Flash (763B · IQ1_S)';
      default:
        return fallback;
    }
  }

  /// Short human role tag shown next to a model name, or `null` for generic ones.
  static String? roleTag(InstalledModel m) {
    if (m.fileName == qwen30bA3bFile) return 'Əsas · MoE · Q4 · ~28–42 tok/s';
    if (m.fileName == glm47FlashFile) return 'Sürətli agent · 31B MoE · ~16 tok/s';
    if (m.fileName == qwen3Next80bFile) return 'Ağır MoE · 80B (3B aktiv) · ~27 tok/s';
    if (m.fileName == gptOss120bFile) return 'Nümayiş · MoE · MXFP4 · ~1.8 tok/s';
    if (m.fileName == gemma4E2bFile) return 'Telefon default · 140+ dil · ~113–159 tok/s';
    if (m.fileName == qwen25_7bFile) return 'Telefon / sürət · 7B dense · ~36 tok/s';
    if (m.fileName == deepseekV41FlashFile) return 'Gələcək · 763B · IQ1_S';
    if (isExperimentalModel(m)) return 'Experimental (CPU)';
    return null;
  }

  static String? roleDescription(InstalledModel m) {
    if (m.fileName == qwen30bA3bFile) {
      return 'Qwen3-30B-A3B-Instruct-2507 (UD-Q4_K_XL, ~17.7 GB) — 30.5B ümumi / '
          '3.3B aktiv parametr, 48 qat, 128 ekspert (top-8), 262K kontekst. '
          '16 GB RAM + 8 GB VRAM üçün əsas böyük MoE gündəlik model (Q4, 2-bit deyil). '
          'Ölçülmüş (AC, Engine A / Fastel Server): isti ~28–42 tok/s (tuning medianı '
          '27.95, əvvəlki sessiya 42.14), soyuq ilk sorğu 13.5 tok/s / TTFT 4.3 s, '
          'yüklənmə 4.7–6.5 s, VRAM ~7.3 GB.';
    }
    if (m.fileName == glm47FlashFile) {
      return 'GLM-4.7-Flash (UD-Q4_K_XL, ~17.5 GB) — 31.2B, 47 qat, 64 ekspert '
          '(top-4 + paylaşılan), 202K kontekst. Sürətli ümumi/agent MoE modeli. '
          'Ölçülmüş (AC, Engine A / Fastel Server): ~16 tok/s (6 run medianı 16.18, '
          'soyuq 12.4–12.9), TTFT 3.7 s, yüklənmə 6.4–7.8 s; -rea off ilə birbaşa AZ cavab.';
    }
    if (m.fileName == qwen3Next80bFile) {
      return 'Qwen3-Next-80B-A3B-Instruct (UD-Q2_K_XL, ~30.1 GB) — 80B ümumi / '
          '3B aktiv, 48 qat, 512 ekspert (top-10), 262K kontekst. 16 GB RAM + '
          '8 GB VRAM üçün ağır MoE modeli. Ölçülmüş (AC, Engine A / Fastel Server): '
          'isti ~27 tok/s, soyuq 16.0 tok/s, TTFT 2.25 s, yüklənmə ~4.7 s. '
          'Q2 kvantlaşdırma keyfiyyət güzəşti yaradır.';
    }
    if (m.fileName == gptOss120bFile) {
      return 'OpenAI gpt-oss-120b (MXFP4, ~63.4 GB) — 117B ümumi / ~5.1B aktiv, '
          '36 qat, 128 ekspert (top-4). NVMe-dən ekspert axını ilə işləyən nümayiş '
          'modeli. Ölçülmüş (AC, Engine A / Fastel Server): ~1.8 tok/s, soyuq TTFT '
          '~27 s; harmony reasoning kanalları thinking kartında göstərilir.';
    }
    if (m.fileName == gemma4E2bFile) {
      return 'Gemma 4 E2B-it (Q4_K_M, ~3.1 GB) — 2.3B effektiv / 5.1B ümumi parametr, '
          '140+ dil, 128K kontekst. Android/telefon üçün default model. '
          'MTP köməkçi faylı mtp-gemma-4-E2B-it.gguf ayrıcadır (kataloq elementi deyil). '
          'Ölçülmüş (AC, Engine A / Fastel Server, MTP draft): ~113–159 tok/s, '
          'TTFT 0.57 s; telefon emulyatoru rəqəmləri hələ gözlənilir.';
    }
    if (m.fileName == qwen25_7bFile) {
      return 'Qwen2.5-7B-Instruct (Q4_K_M, ~4.7 GB) — 7.6B dense, 32K kontekst. '
          'Telefon/sürət tieri: riyaziyyat və kod üçün yaxşıdır; Azərbaycan dilində '
          'nəsr zəifdir. Ölçülmüş (AC, Engine A / Fastel Server): ~36 tok/s.';
    }
    if (m.fileName == deepseekV41FlashFile) {
      return 'DeepSeek V4.1 Flash (763B, IQ1_S, 5 şard, ~103.8 GB) — fayl hələ '
          'yoxdur; gələcək nümayiş modeli. Sürət: ölçüləcək.';
    }
    if (isExperimentalModel(m)) {
      return 'Experimental (CPU): üçüncü tərəf/eksperimental arxitektura, tətbiqdə '
          'yalnız CPU ilə işləyir. Fastel sürəti deyil.';
    }
    return null;
  }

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
      if (isHelperFile(m.fileName)) continue;
      if (m.file.existsSync()) {
        _models.add(
          InstalledModel(
            fileName: m.fileName,
            displayName: canonicalName(
              m.fileName,
              m.displayName.isNotEmpty
                  ? m.displayName
                  : _prettyName(m.fileName),
            ),
            repoId: m.repoId,
            quant: m.quant,
            bytes: m.bytes,
            addedAt: m.addedAt,
            architecture: m.architecture,
            dirPath: m.dirPath,
          ),
        );
        seen.add(m.file.path);
      }
    }

    // Adopt GGUF files that are not in the index yet.
    if (AppPaths.modelsDir.existsSync()) {
      for (final entity in AppPaths.modelsDir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.toLowerCase().endsWith('.gguf')) continue;
        if (isHelperFile(name)) continue;
        if (seen.contains(entity.path)) continue;
        final size = entity.lengthSync();
        _models.add(
          InstalledModel(
            fileName: name,
            displayName: canonicalName(name, _prettyName(name)),
            repoId: '',
            quant: Fit.parseQuant(name),
            bytes: size,
            addedAt: entity.lastModifiedSync(),
          ),
        );
      }
    }

    // Desktop: Qwen3-30B-A3B → GLM-4.7-Flash → Qwen3-Next-80B → gpt-oss-120b
    // → Qwen2.5-7B → Gemma 4 E2B. Phone: Gemma 4 E2B → Qwen2.5-7B first, then
    // the big MoE models. DeepSeek stays last until its file exists.
    int rank(InstalledModel m) {
      final desktop = switch (m.fileName) {
        qwen30bA3bFile => 0,
        glm47FlashFile => 1,
        qwen3Next80bFile => 2,
        gptOss120bFile => 3,
        qwen25_7bFile => 4,
        gemma4E2bFile => 5,
        deepseekV41FlashFile => 6,
        _ => 7,
      };
      if (!Platform.isAndroid) return desktop;
      final android = switch (m.fileName) {
        gemma4E2bFile => 0,
        qwen25_7bFile => 1,
        qwen30bA3bFile => 2,
        glm47FlashFile => 3,
        qwen3Next80bFile => 4,
        gptOss120bFile => 5,
        deepseekV41FlashFile => 6,
        _ => 7,
      };
      return android;
    }
    _models.sort((a, b) {
      final r = rank(a).compareTo(rank(b));
      return r != 0 ? r : b.addedAt.compareTo(a.addedAt);
    });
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
        dirPath: model.dirPath,
      );
      final index = _models.indexWhere((m) => m.file.path == model.file.path);
      if (index >= 0) _models[index] = updated;
      await _writeIndex();
      notifyListeners();
      return updated;
    } catch (_) {
      return null;
    }
  }

  Future<void> add(InstalledModel model) async {
    _models.removeWhere((m) => m.file.path == model.file.path);
    _models.insert(0, model);
    _plans.remove(model.file.path);
    await _writeIndex();
    notifyListeners();
  }

  /// Turns a HuggingFace page link (`/blob/...`) into a direct download link
  /// (`/resolve/...`). Other http(s) URLs pass through unchanged.
  static String normalizeModelUrl(String input) {
    var u = input.trim();
    final hf = RegExp(
      r'^https?://huggingface\.co/([^/]+/[^/]+)/blob/(.+)$',
    ).firstMatch(u);
    if (hf != null) {
      u = 'https://huggingface.co/${hf.group(1)}/resolve/${hf.group(2)}';
    }
    return u;
  }

  /// Downloads a GGUF straight from an http(s) link (e.g. a HuggingFace
  /// `resolve/main/...gguf` URL) into the models folder and registers it.
  Future<InstalledModel> downloadFromUrl(
    String rawUrl, {
    String? displayName,
    void Function(int received, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final url = normalizeModelUrl(rawUrl);
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      throw ArgumentError('Link http:// və ya https:// ilə başlamalıdır');
    }
    var name = uri.pathSegments.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.last)
        : 'model.gguf';
    if (!name.toLowerCase().endsWith('.gguf')) {
      final base = (displayName != null && displayName.trim().isNotEmpty)
          ? displayName.trim()
          : 'model';
      name = '${base.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-')}.gguf';
    }
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
    final dir = AppPaths.modelsDir;
    await dir.create(recursive: true);
    final target = File('${dir.path}${Platform.pathSeparator}$name');
    final part = File('${target.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.getUrl(uri);
      req.headers.set('User-Agent', 'FastelLLM/1.0');
      final resp = await req.close();
      if (resp.statusCode >= 400) {
        throw HttpException('HTTP ${resp.statusCode}');
      }
      final total = resp.contentLength > 0 ? resp.contentLength : 0;
      final sink = part.openWrite();
      var received = 0;
      var lastTick = DateTime.now();
      try {
        await for (final chunk in resp) {
          if (isCancelled?.call() == true) {
            throw StateError('Yükləmə ləğv edildi');
          }
          sink.add(chunk);
          received += chunk.length;
          final now = DateTime.now();
          if (now.difference(lastTick).inMilliseconds > 150) {
            lastTick = now;
            onProgress?.call(received, total);
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (received < 1024 || (total > 0 && received != total)) {
        try {
          await part.delete();
        } catch (_) {}
        throw HttpException('Yükləmə tamamlanmadı ($received/$total bayt)');
      }
      if (target.existsSync()) await target.delete();
      await part.rename(target.path);
      final model = InstalledModel(
        fileName: name,
        displayName: (displayName != null && displayName.trim().isNotEmpty)
            ? displayName.trim()
            : _prettyName(name),
        repoId: 'URL link',
        quant: Fit.parseQuant(name),
        bytes: target.lengthSync(),
        addedAt: DateTime.now(),
        dirPath: null,
      );
      await add(model);
      onProgress?.call(received, total);
      return model;
    } finally {
      client.close(force: true);
    }
  }

  Future<InstalledModel?> importFile(String path) async {
    final f = File(path);
    if (!f.existsSync() || !path.toLowerCase().endsWith('.gguf')) return null;
    final name = f.uri.pathSegments.last;
    final model = InstalledModel(
      fileName: name,
      displayName: canonicalName(name, _prettyName(name)),
      repoId: '',
      quant: Fit.parseQuant(name),
      bytes: f.lengthSync(),
      addedAt: f.lastModifiedSync(),
      dirPath: f.parent.path,
    );
    await add(model);
    return model;
  }

  Future<void> remove(InstalledModel model) async {
    if (model.dirPath == null) {
      final file = model.file;
      if (file.existsSync()) {
        try {
          await file.delete();
        } on FileSystemException {
          // Fall through: the index is still cleaned up.
        }
      }
    }
    _models.removeWhere((m) => m.file.path == model.file.path);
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
      await AppPaths.modelIndexFile.writeAsString(
        jsonEncode(_models.map((m) => m.toJson()).toList(growable: false)),
      );
    } on FileSystemException {
      // Best effort.
    }
  }

  static String _prettyName(String fileName) {
    var name = fileName;
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    final qMatch = RegExp(
      r'[-.](Q\d(?:_[A-Za-z0-9]+)*|IQ\d[^-]*|F16|F32|BF16)$',
      caseSensitive: false,
    ).firstMatch(name);
    final quantSuffix = qMatch != null
        ? ' (${qMatch.group(1)!.toUpperCase()})'
        : '';
    var base = qMatch != null ? name.substring(0, qMatch.start) : name;
    base = base.replaceAll('_', ' ').trim();
    if (base.isNotEmpty) base = base[0].toUpperCase() + base.substring(1);
    return '$base$quantSuffix';
  }
}
