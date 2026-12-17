import 'package:fastel_core/fastel_core.dart';

import 'catalog/catalog.dart';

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

const List<CuratedModel> kCuratedModels = [
  // ── Featured tiers: one recommended choice per device class ──────────────
  CuratedModel(
    tier: 'Kompakt · 4B',
    title: 'Gemma 3 4B',
    subtitle: '4 GB RAM-lı telefonlar və zəif kompüterlər üçün',
    fileName: 'gemma-3-4b-it-Q4_K_M.gguf',
    repoId: 'unsloth/gemma-3-4b-it-GGUF',
    author: 'unsloth / Google Gemma',
    quant: 'Q4_K_M',
    bytes: 2489894016,
    parameters: 4000000000,
    architecture: 'gemma3',
    contextTrain: 131072,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 3,
    featured: true,
    description:
        '140 dil (Azərbaycan, türk, rus, ingilis daxil) üçün güclü balans. '
        'Riyaziyyat və kodda yaxşıdır; 4 GB RAM-lı cihazlarda işləyir.',
    license: 'gemma-terms',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/unsloth/gemma-3-4b-it-GGUF/resolve/main/gemma-3-4b-it-Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Balans · 4B',
    title: 'Qwen3-4B-Instruct-2507',
    subtitle: '6 GB+ RAM-lı orta cihazlar üçün müasir çoxdilli model',
    fileName: 'Qwen3-4B-Instruct-2507-Q4_K_M.gguf',
    repoId: 'unsloth/Qwen3-4B-Instruct-2507-GGUF',
    author: 'unsloth / Qwen (Alibaba)',
    quant: 'Q4_K_M',
    bytes: 2497281120,
    parameters: 4000000000,
    architecture: 'qwen3',
    contextTrain: 262144,
    isMoe: false,
    available: true,
    ramGbMin: 6,
    storageGbMin: 3,
    featured: true,
    description:
        '119+ dil, güclü riyaziyyat və kod. Apache-2.0 lisenziyası ilə '
        'sərbəst istifadə olunur; 6–8 GB RAM-lı cihazlarda rahat işləyir.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Orta · 8B MoE',
    title: 'Edge0-8B-A1B',
    subtitle: '8 GB RAM-lı telefonlar və 16 GB noutbuklar üçün',
    fileName: 'edge0-recover-q4_k_m.gguf',
    repoId: 'Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF',
    author: 'Edge0 (Recover-LoRA GGUF)',
    quant: 'Q4_K_M',
    bytes: 4823894848,
    parameters: 7923998112,
    architecture: 'bailingmoe3',
    contextTrain: 131072,
    isMoe: true,
    available: true,
    ramGbMin: 8,
    storageGbMin: 5,
    featured: true,
    description:
        '8 milyard parametrli seyrək MoE (128 ekspert, top-8). '
        'Edge0 aşağı-RAM rejimi ilə 2 GB limitdə belə işləyir; '
        'Azərbaycanca cavab verir, bəzən türk sözləri qarışa bilər.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr'],
    downloadUrl:
        'https://huggingface.co/Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF/resolve/main/edge0-recover-q4_k_m.gguf',
  ),
  CuratedModel(
    tier: 'Böyük · 30B MoE',
    title: 'Qwen3-30B-A3B-abliterated',
    subtitle: '12+ GB RAM və 20+ GB boş yaddaş tələb edən güclü MoE',
    fileName: 'Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated.Q4_K_M.gguf',
    repoId: 'mradermacher/Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated-GGUF',
    author: 'mradermacher / huihui-ai / Qwen',
    quant: 'Q4_K_M',
    bytes: 18556687008,
    parameters: 30000000000,
    architecture: 'qwen3moe',
    contextTrain: 262144,
    isMoe: true,
    available: true,
    ramGbMin: 12,
    storageGbMin: 20,
    uncensored: true,
    featured: true,
    description:
        '30 milyard parametrli A3B MoE (hər token üçün ~3B aktiv), sensorsuz '
        'versiya. Güclü iş stansiyaları üçün; aşağı-RAM axını ilə diskdən oxunur.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/mradermacher/Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated-GGUF/resolve/main/Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated.Q4_K_M.gguf',
  ),

  // ── Sensorsuz (abliterated / uncensored) ailələr ─────────────────────────
  CuratedModel(
    tier: 'Sensorsuz · 1.5B',
    title: 'Qwen2.5-1.5B-abliterated',
    subtitle: '2–4 GB RAM-lı çox zəif cihazlar üçün sensorsuz model',
    fileName: 'Qwen2.5-1.5B-Instruct-abliterated.Q4_K_M.gguf',
    repoId: 'mradermacher/Qwen2.5-1.5B-Instruct-abliterated-GGUF',
    author: 'mradermacher / huihui-ai / Qwen',
    quant: 'Q4_K_M',
    bytes: 986049088,
    parameters: 1540000000,
    architecture: 'qwen2',
    contextTrain: 32768,
    isMoe: false,
    available: true,
    ramGbMin: 3,
    storageGbMin: 2,
    uncensored: true,
    description:
        'Çox kiçik və sürətli sensorsuz model. Azərbaycan, türk, rus və ingilis '
        'dillərində qısa cavablar üçün; 4 GB RAM-lı telefonlara uyğundur.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/mradermacher/Qwen2.5-1.5B-Instruct-abliterated-GGUF/resolve/main/Qwen2.5-1.5B-Instruct-abliterated.Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Kompakt · 1.5B',
    title: 'Qwen2.5-1.5B-Instruct',
    subtitle: '2–4 GB RAM-lı cihazlar üçün standart kiçik model',
    fileName: 'qwen2.5-1.5b-instruct-q4_k_m.gguf',
    repoId: 'Qwen/Qwen2.5-1.5B-Instruct-GGUF',
    author: 'Qwen (Alibaba)',
    quant: 'Q4_K_M',
    bytes: 1117320736,
    parameters: 1540000000,
    architecture: 'qwen2',
    contextTrain: 32768,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 2,
    description:
        'Rəsmi Qwen 1.5B modeli. 29+ dil, sürətli cavab, aşağı RAM tələbi; '
        '4 GB RAM-lı telefon və zəif noutbuklar üçün.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
  ),
  CuratedModel(
    tier: 'Sensorsuz · 4B',
    title: 'Qwen3-4B-2507-abliterated',
    subtitle: '6 GB+ RAM-lı cihazlar üçün sensorsuz balans modeli',
    fileName: 'Huihui-Qwen3-4B-Instruct-2507-abliterated.Q4_K_M.gguf',
    repoId: 'mradermacher/Huihui-Qwen3-4B-Instruct-2507-abliterated-GGUF',
    author: 'mradermacher / huihui-ai / Qwen',
    quant: 'Q4_K_M',
    bytes: 2497281312,
    parameters: 4000000000,
    architecture: 'qwen3',
    contextTrain: 262144,
    isMoe: false,
    available: true,
    ramGbMin: 6,
    storageGbMin: 3,
    uncensored: true,
    description:
        'Qwen3-4B-Instruct-2507-nin sensorsuz (abliterated) versiyası. '
        '119+ dil, kod və riyaziyyat; 6–8 GB RAM-lı cihazlarda yaxşı işləyir.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/mradermacher/Huihui-Qwen3-4B-Instruct-2507-abliterated-GGUF/resolve/main/Huihui-Qwen3-4B-Instruct-2507-abliterated.Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Sensorsuz · 4B',
    title: 'Gemma 3 4B abliterated',
    subtitle: '4 GB+ RAM-lı cihazlar üçün sensorsuz Gemma',
    fileName: 'gemma-3-4b-it-abliterated.Q4_K_M.gguf',
    repoId: 'mradermacher/gemma-3-4b-it-abliterated-GGUF',
    author: 'mradermacher / mlabonne / Google Gemma',
    quant: 'Q4_K_M',
    bytes: 2489894464,
    parameters: 4000000000,
    architecture: 'gemma3',
    contextTrain: 131072,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 3,
    uncensored: true,
    description:
        'Gemma 3 4B-nin sensorsuz (abliterated) versiyası. 140 dil, '
        'riyaziyyat və kod; Gemma lisenziyası qüvvədədir.',
    license: 'gemma-terms',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/mradermacher/gemma-3-4b-it-abliterated-GGUF/resolve/main/gemma-3-4b-it-abliterated.Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Sensorsuz · 8B',
    title: 'Qwen3-8B-abliterated-v2',
    subtitle: '8 GB+ RAM-lı cihazlar üçün sensorsuz güclü model',
    fileName: 'Huihui-Qwen3-8B-abliterated-v2.Q4_K_M.gguf',
    repoId: 'mradermacher/Huihui-Qwen3-8B-abliterated-v2-GGUF',
    author: 'mradermacher / huihui-ai / Qwen',
    quant: 'Q4_K_M',
    bytes: 5027780352,
    parameters: 8000000000,
    architecture: 'qwen3',
    contextTrain: 40960,
    isMoe: false,
    available: true,
    ramGbMin: 8,
    storageGbMin: 6,
    uncensored: true,
    description:
        'Qwen3-8B-nin sensorsuz versiyası: güclü kod, riyaziyyat və çoxdilli '
        'danışıq. 8 GB+ RAM-lı cihazlarda GPU ilə sürətlidir.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/mradermacher/Huihui-Qwen3-8B-abliterated-v2-GGUF/resolve/main/Huihui-Qwen3-8B-abliterated-v2.Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Türkcə · 8B',
    title: 'Turkish-Llama-8B-Instruct',
    subtitle: 'Türk dili üçün xüsusi hazırlanmış 8B model',
    fileName: 'Turkish-Llama-8b-Instruct-v0.1.Q4_K_M.gguf',
    repoId: 'ytu-ce-cosmos/Turkish-Llama-8b-Instruct-v0.1-GGUF',
    author: 'YTÜ COSMOS',
    quant: 'Q4_K_M',
    bytes: 4920733952,
    parameters: 8000000000,
    architecture: 'llama',
    contextTrain: 8192,
    isMoe: false,
    available: true,
    ramGbMin: 8,
    storageGbMin: 6,
    description:
        'Türk dili üçün xüsusi təlim edilmiş Llama 8B. Türkcə cavablar üçün '
        'nəzərdə tutulub; Azərbaycan və rus dilləri məhduddur.',
    license: 'llama3',
    languages: ['tr', 'en'],
    downloadUrl:
        'https://huggingface.co/ytu-ce-cosmos/Turkish-Llama-8b-Instruct-v0.1-GGUF/resolve/main/Turkish-Llama-8b-Instruct-v0.1.Q4_K_M.gguf',
  ),

  // ── Optional first-party Fastel LLM Lite (small, own fine-tune) ──────────
  CuratedModel(
    tier: 'Öz modelimiz · 1B',
    title: 'Fastel LLM 2.3 Lite (opsional)',
    subtitle: 'Fastel LLM komandasının öz kiçik modeli — 4 GB+ cihazlar üçün',
    fileName: 'fastellm-2.3-lite-Q4_K_M.gguf',
    repoId: 'randomjs21e/Fastel-LLM',
    author: 'Fastel LLM komandası',
    quant: 'Q4_K_M',
    bytes: 1021880128,
    parameters: 1000000000,
    architecture: 'gemma3',
    contextTrain: 32768,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 2,
    description:
        'Fastel LLM komandasının öz 1B modeli (Gemma 3 1B əsasında fine-tune). '
        'Azərbaycanca qısa cavablar və offline köməkçi üçün opsional seçim.',
    license: 'apache-2.0',
    languages: ['az', 'en', 'tr'],
    downloadUrl:
        'https://github.com/randomjs21e/Fastel-LLM/releases/download/v0.3.0/fastellm-2.3-lite-Q4_K_M.gguf',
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

  /// Best default model for this device among featured tiers.
  static CuratedModel recommended(DeviceProfile d) {
    final ram = ramGb(d);
    final free = storageGb(d);
    final gemma = _byFileName('gemma-3-4b-it-Q4_K_M.gguf')!;
    final qwen4 = _byFileName('Qwen3-4B-Instruct-2507-Q4_K_M.gguf')!;
    final edge0 = _byFileName('edge0-recover-q4_k_m.gguf')!;
    final qwen30 = _byFileName(
        'Huihui-Qwen3-30B-A3B-Instruct-2507-abliterated.Q4_K_M.gguf')!;

    if (d.platform == FastelPlatform.android) {
      // Phones are CPU/bandwidth-limited: default to the fastest 1.5B model
      // (Q4_K_M, ~1.1 GB) so first-run chat is responsive even on 4 GB
      // devices. Bigger 4B / MoE models stay one tap away in the library.
      final qwen15 = _byFileName('qwen2.5-1.5b-instruct-q4_k_m.gguf')!;
      if (free < qwen15.storageGbMin + 1) return gemma;
      return qwen15;
    }
    if (ram >= 12 && free >= 20 && qwen30.available) return qwen30;
    if (ram >= 8 && free >= 5) return edge0;
    if (ram >= 6 && free >= 3) return qwen4;
    return gemma;
  }

  static String recommendationReason(DeviceProfile d, CuratedModel m) {
    final ram = ramGb(d);
    final free = storageGb(d);
    if (!m.available) {
      return 'Bu model hələ hazırlanır və hazırda yüklənmir.';
    }
    if (free < m.storageGbMin) {
      return 'Bu cihazda $free GB boş yaddaş var; model üçün ən azı '
          '${m.storageGbMin} GB lazımdır.';
    }
    if (ram < m.ramGbMin - 2) {
      return 'Bu cihazda $ram GB RAM var; model üçün ən azı ${m.ramGbMin} GB '
          'tövsİyə olunur, ona görə bu cihazda ağır işləyə bilər.';
    }
    if (ram < m.ramGbMin) {
      return 'Model işləyə bilər, amma yavaş ola bilər; '
          '${m.ramGbMin}+ GB RAM tövsiyə olunur.';
    }
    if (m.isMoe) {
      return '$ram GB RAM üçün yaxşı seçimdir. Edge0 aşağı-RAM rejimi '
          'modeli təxminən 2 GB limitlə işlədir.';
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
    if (m.isMoe && ram >= 8) return 'Yaxşı işləyir · 2 GB limit';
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
