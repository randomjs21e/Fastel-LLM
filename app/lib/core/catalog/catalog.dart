import 'dart:math' as math;

import 'package:fastel_core/fastel_core.dart';

/// Compatibility vocabulary shared by the catalogue, chat and settings screens.
enum FitVerdict {
  /// Everything fits in RAM: no expert streaming needed.
  comfortable,

  /// Most experts stay resident; occasional misses.
  good,

  /// Real streaming; expect pauses and thermal throttle.
  borderline,

  /// Cannot run at any context size.
  unsupported,

  /// Not estimated yet.
  unknown,
}

enum SpeedClass { fast, ok, slow, verySlow }

/// One downloadable GGUF file.
class ModelVariant {
  const ModelVariant({
    required this.fileName,
    required this.quant,
    required this.bytes,
    required this.downloadUrl,
  });

  final String fileName;
  final String quant;
  final int bytes;
  final String downloadUrl;

  /// `-00001-of-00004` split files are folded into the parent variant.
  bool get isSplit => fileName.contains('-of-');
}

/// A Hugging Face repository, reduced to what the UI needs.
class CatalogModel {
  CatalogModel({
    required this.repoId,
    required this.displayName,
    required this.author,
    required this.downloads,
    required this.likes,
    required this.license,
    required this.languages,
    required this.architecture,
    required this.parameters,
    required this.contextTrain,
    required this.variants,
    required this.isMoe,
    this.isRecommended = false,
    this.isExperimental = false,
    // NEW: Link to a specific Persona/Role defined in AppSettings
    this.roleId = 'default', 
  });

  final String repoId;
  final String displayName;
  final String author;
  final int downloads;
  final int likes;
  final String license;
  final List<String> languages;
  final String architecture;

  /// Reported by the Hub's GGUF metadata when available.
  final int parameters;
  final int contextTrain;
  final List<ModelVariant> variants;
  final bool isMoe;

  /// Pinned first: the Fastel fine-tune, or a curated default.
  final bool isRecommended;

  /// Architecture outside the supported matrix.
  final bool isExperimental;

  /// Persona/role this catalogue entry is linked to.
  final String roleId;

  String get cleanName {
    var name = displayName.replaceAll('_', ' ').trim();
    for (final suffix in const ['-GGUF', '-gguf', ' GGUF']) {
      if (name.toLowerCase().endsWith(suffix.toLowerCase())) {
        name = name.substring(0, name.length - suffix.length).trim();
      }
    }
    return name;
  }

  /// Params in billions, for display. 0 when unknown.
  double get parametersB => parameters <= 0 ? 0 : parameters / 1e9;

  /// Rank used for the default sort: closer to the device budget is better.
  int get popularity => downloads;
}

/// Result of estimating a model against a device.
class FitEstimate {
  const FitEstimate({
    required this.verdict,
    required this.speed,
    required this.tokensPerSecondMin,
    required this.tokensPerSecondMax,
    required this.requiredRamBytes,
    required this.hotBytes,
    required this.expertShare,
    required this.isEstimate,
    // NEW: Link to a specific Persona/Role
    required this.roleId,
  });

  final FitVerdict verdict;
  final SpeedClass speed;
  final int tokensPerSecondMin;
  final int tokensPerSecondMax;
  final int requiredRamBytes;

  /// Bytes of expert weights that can stay resident.
  final int hotBytes;

  /// Fraction of weights that live in expert tensors, 0..1.
  final double expertShare;

  /// True when derived from file size only (no GGUF header available yet).
  final bool isEstimate;

  /// Persona/role this estimate is linked to.
  final String roleId;

  bool get runs => verdict != FitVerdict.unsupported;
}

abstract final class Fit {
  static const int _computeBytes = 384 * 1024 * 1024;

  /// Architectures the engine is validated against. Everything else is shown
  /// only when "experimental" is enabled.
  static const Set<String> supportedArch = {
    'llama',
    'gemma',
    'gemma2',
    'gemma3',
    'gemma3n',
    'qwen2',
    'qwen2moe',
    'qwen2vl',
    'qwen3',
    'qwen3moe',
    'qwen3_next',
    'qwen3next',
    'gemma4',
    'glm4_moe_lite',
    'glm4moe',
    'phi3',
    'gpt-oss',
    'granitemoe',
    'granite',
    'bailingmoe3',
  };

  /// Families known to route through experts.
  static const Set<String> moeArch = {
    'qwen2moe',
    'qwen3moe',
    'qwen3_next',
    'qwen3next',
    'glm4_moe_lite',
    'glm4moe',
    'gpt-oss',
    'granitemoe',
    'mixtral',
    'deepseek2',
    'phimoe',
    'bailingmoe3',
  };

  static bool isMoeArch(String arch) => moeArch.contains(arch.toLowerCase());

  /// Device budget in bytes.
  ///
  /// The free-RAM number alone is misleading: the OS reclaims cached pages on
  /// demand, so we assume a quarter of the physical memory is reclaimable,
  /// cap the result at 65 % of RAM and never drop below an eighth of it. The
  /// device-class cap then keeps a 24 GB desktop from trying to hold a 40 GB
  /// model.
  static int budgetBytes(DeviceProfile device) {
    final total = device.ramTotalBytes;
    final capGb = switch (total >> 30) {
      <= 6 => 4,
      <= 8 => 6,
      <= 12 => 10,
      _ => 14,
    };
    final cap = capGb * 1024 * 1024 * 1024;
    if (total <= 0) return math.max(256 * 1024 * 1024, cap);

    var budget = (total * 0.65).round();
    final live = device.ramAvailableBytes + (total * 0.25).round();
    if (live < budget) budget = live;
    final floor = total ~/ 8;
    if (budget < floor) budget = floor;

    return math.max(256 * 1024 * 1024, math.min(budget, cap));
  }

  /// Estimates fit and speed from the data available *before* downloading.
  ///
  /// [denseFraction] is 1.0 for dense models and typically 0.2–0.4 for MoE
  /// checkpoints. Once the GGUF header has been probed, callers pass the exact
  /// value from [ModelInfo.expertShare].
  static FitEstimate estimate({
    required int fileBytes,
    required bool isMoe,
    required DeviceProfile device,
    double? denseFraction,
    int context = 4096,
    bool isEstimate = true,
    // NEW: Persona ID for the estimation
    String roleId = 'default', 
  }) {
    final budget = budgetBytes(device);

    final dense = denseFraction == null
        ? (isMoe ? fileBytes * 0.32 : fileBytes.toDouble())
        : fileBytes * denseFraction;
    final expert = math.max(0.0, fileBytes - dense);

    // KV cache: ~8 % of file size at 4k context for a q8 cache, scaled by ctx.
    final kv = fileBytes * 0.08 * (context / 4096);
    final fixed = dense + kv + _computeBytes;
    final hot = math.max(0.0, budget - fixed);

    final FitVerdict verdict;
    if (fixed > budget) {
      verdict = FitVerdict.unsupported;
    } else if (expert == 0 || hot >= expert) {
      verdict = FitVerdict.comfortable;
    } else if (hot >= expert * 0.5) {
      verdict = FitVerdict.good;
    } else if (hot >= expert * 0.2) {
      verdict = FitVerdict.borderline;
    } else {
      verdict = FitVerdict.borderline;
    }

    // Bytes touched on every token.
    final active = isMoe ? fileBytes * 0.30 : fileBytes.toDouble();
    final resident = math.min(active, hot);
    final streamed = math.max(0.0, active - resident);

    // Rough platform constants; refined once we have real telemetry.
    final ramGbPerSec = device.platform == FastelPlatform.android ? 18.0 : 40.0;
    final flashMbPerSec =
        device.platform == FastelPlatform.android ? 700.0 : 2000.0;

    final ms = (resident / (ramGbPerSec * 1e9) +
            streamed / (flashMbPerSec * 1e6)) *
        1000.0;
    final tps = ms <= 0 ? 60.0 : 1000.0 / ms;
    final minTps = math.max(1, (tps * 0.55).round());
    final maxTps = math.max(minTps + 1, (tps * 1.35).round());

    final speed = switch (minTps) {
      < 2 => SpeedClass.verySlow,
      < 5 => SpeedClass.slow,
      < 12 => SpeedClass.ok,
      _ => SpeedClass.fast,
    };

    return FitEstimate(
      verdict: verdict,
      speed: speed,
      tokensPerSecondMin: minTps,
      tokensPerSecondMax: maxTps,
      requiredRamBytes: fixed.ceil(),
      hotBytes: hot.floor(),
      expertShare: fileBytes == 0 ? 0 : expert / fileBytes,
      isEstimate: isEstimate,
      roleId: roleId,
    );
  }

  /// Exact fit from a probed [ModelInfo].
  static FitEstimate fromProbed(
    ModelInfo info,
    DeviceProfile device, {
    int? context,
    // NEW: Persona ID from the ModelInfo
    String? roleId,
  }) {
    final ctx = context ?? (info.contextLength > 0 ? info.contextLength : 4096);
    return estimate(
      fileBytes: info.fileBytes,
      isMoe: info.isMoE,
      device: device,
      denseFraction: info.fileBytes == 0
          ? 1.0
          : info.denseBytes / info.fileBytes,
      context: ctx,
      isEstimate: false,
      roleId: roleId ?? 'default',
    );
  }

  /// Parses `Q4_K_M`, `IQ3_XS`, `F16`, … from a GGUF filename.
  static String parseQuant(String fileName) {
    final upper = fileName.toUpperCase();
    final explicit = RegExp(r'(IQ\d[A-Z0-9_]*|Q\d+(?:_K(?:_[SMLXL])?)?|BF16|F16|F32)')
        .allMatches(upper)
        .map((m) => m.group(1)!)
        .where((q) => q != 'GGUF')
        .toList();
    if (explicit.isEmpty) return 'GGUF';
    return explicit.last;
  }
}
