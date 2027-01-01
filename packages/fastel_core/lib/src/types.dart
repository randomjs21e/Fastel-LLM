/// Plain Dart value types exchanged with the engine.
///
/// Nothing here holds native memory: these objects are safe to keep in state,
/// send across isolates, and persist.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'native_bindings.dart';

/// Error raised by the engine. [code] is a [FastelStatus] value.
class FastelException implements Exception {
  FastelException(this.code, this.message, {this.detail});

  final int code;
  final String message;
  final String? detail;

  bool get isOutOfMemory => code == FastelStatus.outOfMemory;
  bool get isCancelled => code == FastelStatus.cancelled;

  @override
  String toString() => detail == null || detail!.isEmpty
      ? 'FastelException($code): $message'
      : 'FastelException($code): $message — $detail';
}

/// Everything the engine needs before it loads a model.
///
/// The defaults are tuned for phones: mmap on, q8_0 KV cache, automatic thread
/// and context sizing, and full auto-placement of MoE experts.
class EngineConfig {
  const EngineConfig({
    this.threads = 0,
    this.gpuLayers = -1,
    this.contextLength = 0,
    this.batch = 512,
    this.microBatch = 128,
    this.useMmap = true,
    this.useMlock = false,
    this.flashAttention,
    this.kvType = KvType.auto,
    this.cpuMoeLayers = -1,
    this.seed = -1,
    this.hotExpertBytes = 0,
    this.memoryBudgetMb = 0,
    this.reuseCache = true,
    this.thinking = 0,
    this.moeCacheMb = 0,
    this.moeCacheCpuShare = 0.0,
    this.specNgram = 4,
    this.draftModelPath = '',
    this.draftTokens = 4,
  });

  /// 0 = physical cores - 1.
  final int threads;

  /// -1 = auto, 0 = CPU only, N = offload N layers.
  final int gpuLayers;

  /// 0 = auto-fit to the device's free memory.
  final int contextLength;

  final int batch;
  final int microBatch;
  final bool useMmap;
  final bool useMlock;

  /// null = auto, true = on, false = off.
  final bool? flashAttention;

  final int kvType;

  /// -1 = auto, 0 = all experts on GPU, N = first N layers' experts on CPU.
  final int cpuMoeLayers;

  final int seed;

  /// Tier-1 expert budget in bytes; 0 = auto.
  final int hotExpertBytes;

  /// Working-set cap in MB: 0 = auto (off unless extreme RAM pressure), -1 = off, N = MB.
  final int memoryBudgetMb;

  /// Reuse the KV prefix between turns instead of re-prefilling the whole chat.
  final bool reuseCache;

  /// -1 = model default, 0 = thinking off (fast), 1 = on.
  final int thinking;

  /// MoE VRAM expert cache in MiB: 0 = auto, -1 = off, N = MiB.
  final int moeCacheMb;

  /// Share of MoE cache misses computed on the CPU (0..1).
  final double moeCacheCpuShare;

  /// Self-speculative n-gram draft length: 0 = off, N > 0 = max draft tokens.
  final int specNgram;

  /// Optional lossless draft model GGUF path (same tokenizer as target).
  /// Draft proposes tokens greedily, target verifies with exact logits.
  /// Empty string = disabled. Takes precedence over [specNgram] when loaded.
  final String draftModelPath;

  /// Maximum number of tokens the draft model proposes per verification pass.
  final int draftTokens;

  EngineConfig copyWith({
    int? threads,
    int? gpuLayers,
    int? contextLength,
    int? batch,
    int? microBatch,
    bool? useMmap,
    bool? useMlock,
    bool? flashAttention,
    int? kvType,
    int? cpuMoeLayers,
    int? seed,
    int? hotExpertBytes,
    int? memoryBudgetMb,
    bool? reuseCache,
    int? thinking,
    int? moeCacheMb,
    double? moeCacheCpuShare,
    int? specNgram,
    String? draftModelPath,
    int? draftTokens,
  }) {
    return EngineConfig(
      threads: threads ?? this.threads,
      gpuLayers: gpuLayers ?? this.gpuLayers,
      contextLength: contextLength ?? this.contextLength,
      batch: batch ?? this.batch,
      microBatch: microBatch ?? this.microBatch,
      useMmap: useMmap ?? this.useMmap,
      useMlock: useMlock ?? this.useMlock,
      flashAttention: flashAttention ?? this.flashAttention,
      kvType: kvType ?? this.kvType,
      cpuMoeLayers: cpuMoeLayers ?? this.cpuMoeLayers,
      seed: seed ?? this.seed,
      hotExpertBytes: hotExpertBytes ?? this.hotExpertBytes,
      memoryBudgetMb: memoryBudgetMb ?? this.memoryBudgetMb,
      reuseCache: reuseCache ?? this.reuseCache,
      thinking: thinking ?? this.thinking,
      moeCacheMb: moeCacheMb ?? this.moeCacheMb,
      moeCacheCpuShare: moeCacheCpuShare ?? this.moeCacheCpuShare,
      specNgram: specNgram ?? this.specNgram,
      draftModelPath: draftModelPath ?? this.draftModelPath,
      draftTokens: draftTokens ?? this.draftTokens,
    );
  }

  Map<String, Object?> toJson() => {
        'threads': threads,
        'gpuLayers': gpuLayers,
        'contextLength': contextLength,
        'batch': batch,
        'microBatch': microBatch,
        'useMmap': useMmap,
        'useMlock': useMlock,
        'flashAttention': flashAttention,
        'kvType': kvType,
        'cpuMoeLayers': cpuMoeLayers,
        'seed': seed,
        'hotExpertBytes': hotExpertBytes,
        'memoryBudgetMb': memoryBudgetMb,
        'reuseCache': reuseCache,
        'thinking': thinking,
        'moeCacheMb': moeCacheMb,
        'moeCacheCpuShare': moeCacheCpuShare,
        'specNgram': specNgram,
        'draftModelPath': draftModelPath,
        'draftTokens': draftTokens,
      };

  factory EngineConfig.fromJson(Map<String, Object?> json) => EngineConfig(
        threads: json['threads'] as int? ?? 0,
        gpuLayers: json['gpuLayers'] as int? ?? -1,
        contextLength: json['contextLength'] as int? ?? 0,
        batch: json['batch'] as int? ?? 512,
        microBatch: json['microBatch'] as int? ?? 128,
        useMmap: json['useMmap'] as bool? ?? true,
        useMlock: json['useMlock'] as bool? ?? false,
        flashAttention: json['flashAttention'] as bool?,
        kvType: json['kvType'] as int? ?? KvType.auto,
        cpuMoeLayers: json['cpuMoeLayers'] as int? ?? -1,
        seed: json['seed'] as int? ?? -1,
        hotExpertBytes: json['hotExpertBytes'] as int? ?? 0,
        memoryBudgetMb: json['memoryBudgetMb'] as int? ?? 0,
        reuseCache: json['reuseCache'] as bool? ?? true,
        thinking: json['thinking'] as int? ?? 0,
        moeCacheMb: json['moeCacheMb'] as int? ?? 0,
        moeCacheCpuShare: (json['moeCacheCpuShare'] as num?)?.toDouble() ?? 0.0,
        specNgram: json['specNgram'] as int? ?? 4,
        draftModelPath: json['draftModelPath'] as String? ?? '',
        draftTokens: json['draftTokens'] as int? ?? 4,
      );
}

/// Model facts read from the GGUF header, plus the resolved placement plan.
class ModelInfo {
  const ModelInfo({
    required this.arch,
    required this.layers,
    required this.embeddingSize,
    required this.heads,
    required this.kvHeads,
    required this.experts,
    required this.expertsUsed,
    required this.trainContext,
    required this.fileBytes,
    required this.denseBytes,
    required this.expertBytes,
    required this.contextLength,
    required this.gpuLayers,
    required this.cpuMoeLayers,
    required this.hotExpertBytes,
    required this.fullResidency,
  });

  final String arch;
  final int layers;
  final int embeddingSize;
  final int heads;
  final int kvHeads;

  /// 0 for dense models.
  final int experts;
  final int expertsUsed;

  final int trainContext;

  final int fileBytes;

  /// Attention, embeddings, norms and output head — always resident.
  final int denseBytes;

  /// All FFN expert tensors — the part that can be streamed.
  final int expertBytes;

  /// Planned context window (0 when this object came straight from `probe`).
  final int contextLength;
  final int gpuLayers;
  final int cpuMoeLayers;
  final int hotExpertBytes;

  /// True when the whole model fits in RAM and nothing has to be streamed.
  final bool fullResidency;

  bool get isMoE => experts > 1;

  /// Fraction of the weights that live in expert tensors, 0..1.
  double get expertShare {
    final total = denseBytes + expertBytes;
    return total == 0 ? 0 : expertBytes / total;
  }

  /// Bytes that still have to come from flash on a cold turn.
  int get coldBytes =>
      fullResidency || expertBytes == 0 ? 0 : (expertBytes - hotExpertBytes).clamp(0, expertBytes);

  Map<String, Object?> toJson() => {
        'arch': arch,
        'layers': layers,
        'embeddingSize': embeddingSize,
        'heads': heads,
        'kvHeads': kvHeads,
        'experts': experts,
        'expertsUsed': expertsUsed,
        'trainContext': trainContext,
        'fileBytes': fileBytes,
        'denseBytes': denseBytes,
        'expertBytes': expertBytes,
        'contextLength': contextLength,
        'gpuLayers': gpuLayers,
        'cpuMoeLayers': cpuMoeLayers,
        'hotExpertBytes': hotExpertBytes,
        'fullResidency': fullResidency,
      };

  factory ModelInfo.fromJson(Map<String, Object?> json) => ModelInfo(
        arch: json['arch'] as String? ?? '',
        layers: json['layers'] as int? ?? 0,
        embeddingSize: json['embeddingSize'] as int? ?? 0,
        heads: json['heads'] as int? ?? 0,
        kvHeads: json['kvHeads'] as int? ?? 0,
        experts: json['experts'] as int? ?? 0,
        expertsUsed: json['expertsUsed'] as int? ?? 0,
        trainContext: json['trainContext'] as int? ?? 0,
        fileBytes: json['fileBytes'] as int? ?? 0,
        denseBytes: json['denseBytes'] as int? ?? 0,
        expertBytes: json['expertBytes'] as int? ?? 0,
        contextLength: json['contextLength'] as int? ?? 0,
        gpuLayers: json['gpuLayers'] as int? ?? 0,
        cpuMoeLayers: json['cpuMoeLayers'] as int? ?? 0,
        hotExpertBytes: json['hotExpertBytes'] as int? ?? 0,
        fullResidency: json['fullResidency'] as bool? ?? false,
      );

  /// Reads a [FastelModelInfoNative] that the engine has already filled in.
  factory ModelInfo.fromNative(Pointer<FastelModelInfoNative> p) {
    final ref = p.ref;
    final archBytes = ref.arch;
    var len = 0;
    while (len < 64 && archBytes[len] != 0) {
      len++;
    }
    final arch = len == 0
        ? ''
        : ascii.decode(Uint8List.fromList(
            List<int>.generate(len, (i) => archBytes[i]),
          ));
    return ModelInfo(
      arch: arch,
      layers: ref.nLayer,
      embeddingSize: ref.nEmbd,
      heads: ref.nHead,
      kvHeads: ref.nHeadKv,
      experts: ref.nExpert,
      expertsUsed: ref.nExpertUsed,
      trainContext: ref.nCtxTrain,
      fileBytes: ref.fileBytes,
      denseBytes: ref.denseBytes,
      expertBytes: ref.expertBytes,
      contextLength: ref.nCtx,
      gpuLayers: ref.nGpuLayers,
      cpuMoeLayers: ref.nCpuMoe,
      hotExpertBytes: ref.hotExpertBytes,
      fullResidency: ref.fullResidency != 0,
    );
  }
}

/// A model fact sheet together with the plan the engine would use to run it.
class PlanResult {
  const PlanResult({required this.info, required this.fits});

  final ModelInfo info;

  /// False when the model cannot be run on this device even at the smallest
  /// context window. The UI must show this as a hard "won't run", not a warning.
  final bool fits;

  Map<String, Object?> toJson() => {'info': info.toJson(), 'fits': fits};

  factory PlanResult.fromJson(Map<String, Object?> json) => PlanResult(
        info: ModelInfo.fromJson(
            (json['info'] as Map).cast<String, Object?>()),
        fits: json['fits'] as bool? ?? false,
      );
}

/// A single turn in a conversation.
class ChatMessage {
  const ChatMessage(this.role, this.content);

  const ChatMessage.system(this.content) : role = 'system';
  const ChatMessage.user(this.content) : role = 'user';
  const ChatMessage.assistant(this.content) : role = 'assistant';

  final String role;
  final String content;

  Map<String, String> toJson() => {'role': role, 'content': content};

  factory ChatMessage.fromJson(Map<String, Object?> json) => ChatMessage(
        json['role'] as String? ?? 'user',
        json['content'] as String? ?? '',
      );
}

class SamplingParams {
  const SamplingParams({
    this.temperature = 0.7,
    this.topP = 0.95,
    this.minP = 0.05,
    this.repeatPenalty = 1.1,
    this.topK = 40,
    this.maxTokens = 0,
    this.seed = -1,
  });

  final double temperature;
  final double topP;
  final double minP;
  final double repeatPenalty;
  final int topK;

  /// 0 = until end of sequence / context limit.
  final int maxTokens;
  final int seed;

  SamplingParams copyWith({
    double? temperature,
    double? topP,
    double? minP,
    double? repeatPenalty,
    int? topK,
    int? maxTokens,
    int? seed,
  }) =>
      SamplingParams(
        temperature: temperature ?? this.temperature,
        topP: topP ?? this.topP,
        minP: minP ?? this.minP,
        repeatPenalty: repeatPenalty ?? this.repeatPenalty,
        topK: topK ?? this.topK,
        maxTokens: maxTokens ?? this.maxTokens,
        seed: seed ?? this.seed,
      );

  Map<String, Object?> toJson() => {
        'temperature': temperature,
        'topP': topP,
        'minP': minP,
        'repeatPenalty': repeatPenalty,
        'topK': topK,
        'maxTokens': maxTokens,
        'seed': seed,
      };

  factory SamplingParams.fromJson(Map<String, Object?> json) => SamplingParams(
        temperature: (json['temperature'] as num?)?.toDouble() ?? 0.7,
        topP: (json['topP'] as num?)?.toDouble() ?? 0.95,
        minP: (json['minP'] as num?)?.toDouble() ?? 0.05,
        repeatPenalty: (json['repeatPenalty'] as num?)?.toDouble() ?? 1.1,
        topK: json['topK'] as int? ?? 40,
        maxTokens: json['maxTokens'] as int? ?? 0,
        seed: json['seed'] as int? ?? -1,
      );
}

/// What this device can actually do.
///
/// Everything is measured in native code so the app does not need platform
/// plugins: RAM, storage, cores, page size and CPU feature bits.
class DeviceProfile {
  const DeviceProfile({
    required this.ramTotalBytes,
    required this.ramAvailableBytes,
    required this.storageFreeBytes,
    required this.cpuCores,
    required this.pageSizeBytes,
    required this.platform,
    required this.sdkInt,
    required this.features,
  });

  final int ramTotalBytes;
  final int ramAvailableBytes;
  final int storageFreeBytes;
  final int cpuCores;
  final int pageSizeBytes;

  /// 0 unknown, 1 Android, 2 Windows, 3 Linux, 4 macOS. See `FastelPlatform`.
  final int platform;
  final int sdkInt;

  /// `FastelFeature` bit mask.
  final int features;

  int get ramTotalGb => (ramTotalBytes / (1 << 30)).round();
  int get ramAvailableGb => (ramAvailableBytes / (1 << 30)).round();

  /// Android 15+ may use 16 KiB pages; a native library built for 4 KiB pages
  /// will not load there, so the UI can surface this.
  bool get hasLargePages => pageSizeBytes >= 16384;

  bool hasFeature(int bit) => (features & bit) != 0;

  List<String> get featureNames => [
        if (hasFeature(FastelFeature.avx2)) 'AVX2',
        if (hasFeature(FastelFeature.avx512)) 'AVX-512',
        if (hasFeature(FastelFeature.dotprod)) 'dotprod',
        if (hasFeature(FastelFeature.i8mm)) 'i8mm',
        if (hasFeature(FastelFeature.sve2)) 'SVE2',
        if (hasFeature(FastelFeature.metal)) 'Metal',
        if (hasFeature(FastelFeature.vulkan)) 'Vulkan',
      ];

  Map<String, Object?> toJson() => {
        'ramTotalBytes': ramTotalBytes,
        'ramAvailableBytes': ramAvailableBytes,
        'storageFreeBytes': storageFreeBytes,
        'cpuCores': cpuCores,
        'pageSizeBytes': pageSizeBytes,
        'platform': platform,
        'sdkInt': sdkInt,
        'features': features,
      };

  factory DeviceProfile.fromJson(Map<String, Object?> json) => DeviceProfile(
        ramTotalBytes: json['ramTotalBytes'] as int? ?? 0,
        ramAvailableBytes: json['ramAvailableBytes'] as int? ?? 0,
        storageFreeBytes: json['storageFreeBytes'] as int? ?? 0,
        cpuCores: json['cpuCores'] as int? ?? 1,
        pageSizeBytes: json['pageSizeBytes'] as int? ?? 4096,
        platform: json['platform'] as int? ?? 0,
        sdkInt: json['sdkInt'] as int? ?? 0,
        features: json['features'] as int? ?? 0,
      );
}

/// `fastel_platform`
abstract final class FastelPlatform {
  static const int unknown = 0;
  static const int android = 1;
  static const int windows = 2;
  static const int linux = 3;
  static const int macos = 4;
}

/// `FASTEL_FEATURE_*`
abstract final class FastelFeature {
  static const int avx2 = 1 << 0;
  static const int avx512 = 1 << 1;
  static const int dotprod = 1 << 2;
  static const int i8mm = 1 << 3;
  static const int sve2 = 1 << 4;
  static const int metal = 1 << 5;
  static const int vulkan = 1 << 6;
}

class BenchResult {
  const BenchResult({
    required this.ttftMs,
    required this.decodeTps,
    required this.prefillTps,
    required this.promptTokens,
    required this.generatedTokens,
    required this.peakRssBytes,
    required this.hotHitRate,
  });

  final double ttftMs;
  final double decodeTps;
  final double prefillTps;
  final int promptTokens;
  final int generatedTokens;
  final int peakRssBytes;
  final double hotHitRate;

  Map<String, Object?> toJson() => {
        'ttftMs': ttftMs,
        'decodeTps': decodeTps,
        'prefillTps': prefillTps,
        'promptTokens': promptTokens,
        'generatedTokens': generatedTokens,
        'peakRssBytes': peakRssBytes,
        'hotHitRate': hotHitRate,
      };

  factory BenchResult.fromJson(Map<String, Object?> json) => BenchResult(
        ttftMs: (json['ttftMs'] as num?)?.toDouble() ?? 0,
        decodeTps: (json['decodeTps'] as num?)?.toDouble() ?? 0,
        prefillTps: (json['prefillTps'] as num?)?.toDouble() ?? 0,
        promptTokens: json['promptTokens'] as int? ?? 0,
        generatedTokens: json['generatedTokens'] as int? ?? 0,
        peakRssBytes: json['peakRssBytes'] as int? ?? 0,
        hotHitRate: (json['hotHitRate'] as num?)?.toDouble() ?? 0,
      );
}

class MemoryStats {
  const MemoryStats({
    required this.rssBytes,
    required this.hotBytes,
    required this.hotExperts,
    required this.hotHits,
    required this.hotMisses,
    required this.flashReadBytes,
    this.wsLimitBytes = 0,
  });

  final int rssBytes;
  final int hotBytes;
  final int hotExperts;
  final int hotHits;
  final int hotMisses;
  final int flashReadBytes;

  /// Edge0 working-set cap in effect, 0 when no cap is applied.
  final int wsLimitBytes;

  double get hotHitRate {
    final total = hotHits + hotMisses;
    return total == 0 ? 0 : hotHits / total;
  }

  Map<String, Object?> toJson() => {
        'rssBytes': rssBytes,
        'hotBytes': hotBytes,
        'hotExperts': hotExperts,
        'hotHits': hotHits,
        'hotMisses': hotMisses,
        'flashReadBytes': flashReadBytes,
        'wsLimitBytes': wsLimitBytes,
      };

  factory MemoryStats.fromJson(Map<String, Object?> json) => MemoryStats(
        rssBytes: json['rssBytes'] as int? ?? 0,
        hotBytes: json['hotBytes'] as int? ?? 0,
        hotExperts: json['hotExperts'] as int? ?? 0,
        hotHits: json['hotHits'] as int? ?? 0,
        hotMisses: json['hotMisses'] as int? ?? 0,
        flashReadBytes: json['flashReadBytes'] as int? ?? 0,
        wsLimitBytes: json['wsLimitBytes'] as int? ?? 0,
      );
}
