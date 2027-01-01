import 'package:fastel_core/fastel_core.dart';

import 'catalog/catalog.dart';
import 'catalog/model_store.dart';

/// One curated model card shown in the Recommended section.
class CuratedModel {
  const CuratedModel({
    required this.tier,
    required this.title,
    required this.subtitle,
    required this.fileName,
    required this.repoId,
    required this.author,
    required this.quant,
    required this.bytes,
    required this.parameters,
    required this.architecture,
    required this.contextTrain,
    required this.isMoe,
    required this.available,
    required this.ramGbMin,
    required this.storageGbMin,
    required this.description,
    this.downloadUrl = '',
    this.license = 'apache-2.0',
    this.languages = const ['az', 'en', 'tr', 'ru'],
    this.uncensored = false,
    this.featured = false,
    this.measured = false,
  });

  final String tier;
  final String title;
  final String subtitle;
  final String fileName;
  final String repoId;
  final String author;
  final String quant;
  final int bytes;
  final int parameters;
  final String architecture;
  final int contextTrain;
  final bool isMoe;
  final bool available;
  final int ramGbMin;
  final int storageGbMin;
  final String description;
  final String downloadUrl;
  final String license;
  final List<String> languages;
  final bool uncensored;
  final bool featured;

  /// True only when tok/s / TTFT numbers were measured on AC and filled in.
  /// Cards without real measurements keep `measured: false` ("ölçüləcək").
  final bool measured;

  CatalogModel toCatalogModel() => CatalogModel(
    repoId: repoId,
    displayName: title,
    author: author,
    downloads: 0,
    likes: 0,
    license: license,
    languages: languages,
    architecture: architecture,
    parameters: parameters,
    contextTrain: contextTrain,
    variants: [
      ModelVariant(
        fileName: fileName,
        quant: quant,
        bytes: bytes,
        downloadUrl: downloadUrl,
      ),
    ],
    isMoe: isMoe,
    isRecommended: featured,
  );
}

/// Curated catalog — the canonical Fastel lineup (desktop order).
///
/// Measurements come from the 2026-12-31 AC tuning session with Engine A
/// (Fastel Server / tandem.cpp). Cards without real measurements keep
/// `measured: false` and show "ölçüləcək" instead of invented numbers.
const List<CuratedModel> kCuratedModels = [
  // ── 1. Primary big MoE daily driver (Q4, NOT 2-bit) ──────────────────────
  CuratedModel(
    tier: 'Əsas · MoE · Q4',
    title: 'Qwen3-30B-A3B (30B-A3B · Q4)',
    subtitle:
        '30.5B ümumi / 3.3B aktiv · 128 ekspert (top-8) · 262K — əsas gündəlik MoE',
    fileName: 'Qwen3-30B-A3B-Instruct-2507-UD-Q4_K_XL.gguf',
    repoId: 'unsloth/Qwen3-30B-A3B-Instruct-2507-GGUF',
    author: 'Qwen (unsloth UD-Q4_K_XL)',
    quant: 'UD-Q4_K_XL',
    bytes: 17690497440,
    parameters: 30500000000,
    architecture: 'qwen3moe',
    contextTrain: 262144,
    isMoe: true,
    available: true,
    ramGbMin: 16,
    storageGbMin: 18,
    featured: true,
    measured: true,
    description:
        'Qwen3-30B-A3B-Instruct-2507 (UD-Q4_K_XL, ~17.7 GB) — 30.5B ümumi / 3.3B aktiv '
        'parametr, 48 qat, 128 ekspert (top-8), 262K kontekst. 16 GB RAM + 8 GB VRAM '
        'üçün əsas böyük MoE gündəlik model (Q4, 2-bit deyil). Ölçülmüş (AC, Engine A / '
        'Fastel Server): isti ~28–42 tok/s (tuning medianı 27.95, əvvəlki sessiya '
        '42.14), soyuq ilk sorğu 13.5 tok/s / TTFT 4.3 s, yüklənmə 4.7–6.5 s, '
        'VRAM ~7.3 GB.',
    downloadUrl: '',
  ),
  // ── 2. Fast general / agent MoE ──────────────────────────────────────────
  CuratedModel(
    tier: 'Sürətli · MoE · 31B',
    title: 'GLM-4.7-Flash (31B · Q4)',
    subtitle:
        '31.2B · 64 ekspert (top-4 + paylaşılan) · 202K — sürətli ümumi/agent MoE',
    fileName: 'GLM-4.7-Flash-UD-Q4_K_XL.gguf',
    repoId: 'unsloth/GLM-4.7-Flash-GGUF',
    author: 'Zhipu GLM (unsloth UD-Q4_K_XL)',
    quant: 'UD-Q4_K_XL',
    bytes: 17520169312,
    parameters: 31200000000,
    architecture: 'glm4_moe_lite',
    contextTrain: 206848,
    isMoe: true,
    available: true,
    ramGbMin: 16,
    storageGbMin: 18,
    featured: true,
    measured: true,
    description:
        'GLM-4.7-Flash (UD-Q4_K_XL, ~17.5 GB) — 31.2B, 47 qat, 64 ekspert '
        '(top-4 + paylaşılan), 202K kontekst. Sürətli ümumi və agent MoE modeli. '
        'Ölçülmüş (AC, Engine A / Fastel Server): ~16 tok/s (6 run medianı 16.18, '
        'soyuq 12.4–12.9), TTFT 3.7 s, yüklənmə 6.4–7.8 s; -rea off ilə birbaşa '
        'Azərbaycan cavabı.',
    downloadUrl: '',
  ),
  // ── 3. Heavy MoE for 16 GB RAM + 8 GB VRAM ───────────────────────────────
  CuratedModel(
    tier: 'Ağır · MoE · 80B',
    title: 'Qwen3-Next-80B-A3B (80B · Q2_K_XL)',
    subtitle:
        '80B ümumi / 3B aktiv · 512 ekspert (top-10) · 262K — 16 GB RAM + 8 GB VRAM üçün',
    fileName: 'Qwen3-Next-80B-A3B-Instruct-UD-Q2_K_XL.gguf',
    repoId: 'unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF',
    author: 'Qwen (unsloth UD-Q2_K_XL)',
    quant: 'UD-Q2_K_XL',
    bytes: 30126545696,
    parameters: 80000000000,
    architecture: 'qwen3_next',
    contextTrain: 262144,
    isMoe: true,
    available: true,
    ramGbMin: 16,
    storageGbMin: 31,
    featured: true,
    measured: true,
    description:
        'Qwen3-Next-80B-A3B-Instruct (UD-Q2_K_XL, ~30.1 GB) — 80B ümumi / 3B aktiv, '
        '48 qat, 512 ekspert (top-10), 262K kontekst. 16 GB RAM + 8 GB VRAM üçün ağır '
        'MoE modeli. Ölçülmüş (AC, Engine A / Fastel Server): isti ~27 tok/s '
        '(soyuq 16.0), TTFT 2.25 s, yüklənmə ~4.7 s. Q2 kvantlaşdırma keyfiyyət '
        'güzəşti yaradır.',
    downloadUrl: '',
  ),
  // ── 4. Showcase ──────────────────────────────────────────────────────────
  CuratedModel(
    tier: 'Nümayiş · MoE · 120B',
    title: 'gpt-oss-120b (MoE · MXFP4)',
    subtitle:
        '117B ümumi / ~5.1B aktiv · 128 ekspert (top-4) · rəsmi MXFP4 — nümayiş modeli',
    fileName: 'gpt-oss-120b-MXFP4.gguf',
    repoId: 'ggml-org/gpt-oss-120b-GGUF',
    author: 'OpenAI gpt-oss (ggml-org MXFP4)',
    quant: 'MXFP4',
    bytes: 63387346208,
    parameters: 117000000000,
    architecture: 'gpt-oss',
    contextTrain: 131072,
    isMoe: true,
    available: true,
    ramGbMin: 16,
    storageGbMin: 64,
    featured: true,
    measured: true,
    description:
        'OpenAI gpt-oss-120b (MXFP4, ~63.4 GB) — 117B ümumi / ~5.1B aktiv parametr, '
        '36 qat, 128 ekspert (top-4). 63.4 GB fayl NVMe-də saxlanılır, ekspertlər '
        'axınla hesablanır; nəhəng model nümayişi üçün. Ölçülmüş (AC, Engine A / '
        'Fastel Server): ~1.8 tok/s, soyuq TTFT ~27 s; harmony reasoning kanalları '
        'thinking kartında göstərilir.',
    downloadUrl: '',
  ),
  // ── 5. Phone / fast tier (second choice on Android) ──────────────────────
  CuratedModel(
    tier: 'Telefon / sürət · 7B',
    title: 'Qwen2.5-7B-Instruct (7B)',
    subtitle:
        '7.6B dense · 32K — telefon/sürət tieri; riyaziyyat və kod (AZ nəsr zəif)',
    fileName: 'Qwen2.5-7B-Instruct-Q4_K_M.gguf',
    repoId: 'bartowski/Qwen2.5-7B-Instruct-GGUF',
    author: 'Qwen (bartowski Q4_K_M)',
    quant: 'Q4_K_M',
    bytes: 4683074240,
    parameters: 7600000000,
    architecture: 'qwen2',
    contextTrain: 32768,
    isMoe: false,
    available: true,
    ramGbMin: 8,
    storageGbMin: 5,
    featured: true,
    measured: true,
    description:
        'Qwen2.5-7B-Instruct (Q4_K_M, ~4.7 GB) — 7.6B dense, 32K kontekst. '
        'Telefon/sürət tieri: riyaziyyat və kod sorğuları üçün yaxşıdır, amma '
        'Azərbaycan dilində nəsr zəifdir. Ölçülmüş (AC, Engine A / Fastel Server): '
        '~36 tok/s.',
    downloadUrl:
        'https://huggingface.co/bartowski/Qwen2.5-7B-Instruct-GGUF/resolve/main/Qwen2.5-7B-Instruct-Q4_K_M.gguf',
  ),
  // ── 6. Default Android / phone model ─────────────────────────────────────
  CuratedModel(
    tier: 'Telefon · 4B sinfi',
    title: 'Gemma 4 E2B-it (Telefon · 4B sinfi)',
    subtitle:
        '2.3B effektiv / 5.1B ümumi · 140+ dil · 128K — Android/telefon default model',
    fileName: 'gemma-4-E2B-it-Q4_K_M.gguf',
    repoId: 'unsloth/gemma-4-E2B-it-GGUF',
    author: 'Google Gemma 4 (unsloth Q4_K_M)',
    quant: 'Q4_K_M',
    bytes: 3106738272,
    parameters: 5100000000,
    architecture: 'gemma4',
    contextTrain: 131072,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 4,
    featured: true,
    measured: true,
    license: 'gemma-terms',
    languages: ['az', 'en', 'tr', 'ru'],
    description:
        'Gemma 4 E2B-it (Q4_K_M, ~3.1 GB) — 2.3B effektiv / 5.1B ümumi parametr, '
        '140+ dil, 128K kontekst. Android/telefon üçün default model. MTP köməkçi '
        'faylı mtp-gemma-4-E2B-it.gguf ayrıcadır (kataloq elementi deyil). '
        'Ölçülmüş (AC, Engine A / Fastel Server, MTP draft): ~113–159 tok/s, '
        'TTFT 0.57 s; telefon emulyatoru rəqəmləri hələ gözlənilir.',
    downloadUrl:
        'https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/gemma-4-E2B-it-Q4_K_M.gguf',
  ),
  // ── 7. Upcoming: DeepSeek V4.1 Flash (file not downloaded yet) ────────────
  CuratedModel(
    tier: 'Gələcək · 763B · IQ1_S',
    title: 'DeepSeek V4.1 Flash (763B · IQ1_S)',
    subtitle:
        '763B · IQ1_S (5 şard, ~103.8 GB) — fayl hələ yoxdur, hazırlanır',
    fileName: 'DeepSeek-V4.1-Flash-1214-IQ1_S-00001-of-00005.gguf',
    repoId: 'DeepSeek V4.1 Flash · IQ1_S (5 şard)',
    author: 'DeepSeek',
    quant: 'IQ1_S',
    bytes: 103840000000,
    parameters: 763000000000,
    architecture: 'deepseek2',
    contextTrain: 0,
    isMoe: true,
    available: false,
    ramGbMin: 16,
    storageGbMin: 104,
    featured: true,
    description:
        'DeepSeek V4.1 Flash (763B, IQ1_S, 5 şard, ~103.8 GB) — fayl hələ endirilməyib; '
        'gələcək nümayiş modeli. Fayl gələnə qədər kart "Hazırlanır" kimi göstərilir. '
        'Sürət: ölçüləcək.',
    downloadUrl: '',
  ),
];

abstract final class DeviceAdvisor {
  static int ramGb(DeviceProfile d) => d.ramTotalBytes ~/ (1 << 30);
  static int storageGb(DeviceProfile d) => d.storageFreeBytes ~/ (1 << 30);

  static String deviceTitle(DeviceProfile d) {
    final platform = switch (d.platform) {
      FastelPlatform.android => 'Android telefon',
      FastelPlatform.windows => 'Windows kompüter',
      FastelPlatform.linux => 'Linux kompüter',
      FastelPlatform.macos => 'macOS kompüter',
      _ => 'Cihaz',
    };
    return platform;
  }

  static String deviceSummary(DeviceProfile d) =>
      '${ramGb(d)} GB RAM · ${d.cpuCores} nüvə · ${storageGb(d)} GB boş yaddaş';

  static CuratedModel? _byFileName(String fileName) {
    for (final m in kCuratedModels) {
      if (m.fileName == fileName) return m;
    }
    return null;
  }

  /// Desktop recommendation order: Qwen3-30B-A3B (primary big MoE daily
  /// driver) → GLM-4.7-Flash → Qwen3-Next-80B-A3B → gpt-oss-120b →
  /// Qwen2.5-7B → Gemma 4 E2B-it.
  static final List<CuratedModel> _desktopOrder = [
    for (final f in [
      ModelStore.qwen30bA3bFile,
      ModelStore.glm47FlashFile,
      ModelStore.qwen3Next80bFile,
      ModelStore.gptOss120bFile,
      ModelStore.qwen25_7bFile,
      ModelStore.gemma4E2bFile,
      ModelStore.deepseekV41FlashFile,
    ])
      if (_byFileName(f) != null) _byFileName(f)!,
  ];

  /// Phone recommendation order: Gemma 4 E2B-it first, Qwen2.5-7B second.
  static final List<CuratedModel> _androidOrder = [
    for (final f in [
      ModelStore.gemma4E2bFile,
      ModelStore.qwen25_7bFile,
    ])
      if (_byFileName(f) != null) _byFileName(f)!,
  ];

  /// Desktop recommendation order (public for tests/diagnostics).
  static List<CuratedModel> get desktopOrder => List.unmodifiable(_desktopOrder);

  /// Phone recommendation order (public for tests/diagnostics).
  static List<CuratedModel> get androidOrder => List.unmodifiable(_androidOrder);

  /// Best default model for this device.
  static CuratedModel recommended(DeviceProfile d) {
    final free = storageGb(d);
    final gemma4 = _byFileName(ModelStore.gemma4E2bFile)!;

    if (d.platform == FastelPlatform.android) {
      for (final m in _androidOrder) {
        if (m.available && free >= m.storageGbMin) return m;
      }
      // Even when storage is tight, Gemma 4 E2B is the phone default; its card
      // then shows the "Yer çatışmır" verdict.
      return gemma4;
    }

    for (final m in _desktopOrder) {
      if (m.available && free >= m.storageGbMin) return m;
    }
    // Storage too tight for the big MoE tiers: fall back to the phone model.
    return gemma4;
  }

  static String recommendationReason(DeviceProfile d, CuratedModel m) {
    final ram = ramGb(d);
    final free = storageGb(d);
    if (!m.available) {
      return 'Bu model hələ hazırlanır və hazırda yüklənmir (fayl hələ yoxdur).';
    }
    if (free < m.storageGbMin) {
      return 'Bu cihazda $free GB boş yaddaş var; model üçün ən azı '
          '${m.storageGbMin} GB lazımdır.';
    }
    if (ram < m.ramGbMin - 2) {
      return 'Bu cihazda $ram GB RAM var; model üçün ən azı ${m.ramGbMin} GB '
          'tövsiyə olunur, ona görə bu cihazda ağır işləyə bilər.';
    }
    if (ram < m.ramGbMin) {
      return 'Model işləyə bilər, amma yavaş ola bilər; '
          '${m.ramGbMin}+ GB RAM tövsiyə olunur.';
    }
    if (m.downloadUrl.isEmpty) {
      return m.description;
    }
    if (m.isMoe) {
      return '$ram GB RAM üçün MoE modelidir; böyük kontekstdə daha çox RAM istifadə edir.';
    }
    return '$ram GB RAM üçün rahat işləyir. ${m.description}';
  }

  /// Plain-language verdict for a model card.
  static String verdictLabel(DeviceProfile d, CuratedModel m) {
    if (!m.available) return 'Hazırlanır';
    final ram = ramGb(d);
    final free = storageGb(d);
    if (free < m.storageGbMin) return 'Yer çatışmır';
    if (ram < m.ramGbMin - 2) return 'Uyğun deyil';
    if (ram < m.ramGbMin) return 'Yavaş ola bilər';
    if (ram >= m.ramGbMin + 4) return 'Rahat işləyir';
    return 'Yaxşı işləyir';
  }

  /// Severity for the card verdict pill:
  /// 0 good, 1 warning, 2 bad, 3 upcoming/unavailable.
  static int verdictLevel(DeviceProfile d, CuratedModel m) {
    if (!m.available) return 3;
    final ram = ramGb(d);
    final free = storageGb(d);
    if (free < m.storageGbMin) return 2;
    if (ram < m.ramGbMin - 2) return 2;
    if (ram < m.ramGbMin) return 1;
    return 0;
  }

  static FitEstimate fit(DeviceProfile d, CuratedModel m) => Fit.estimate(
    fileBytes: m.bytes,
    isMoe: m.isMoe,
    device: d,
    context: 4096,
  );
}
