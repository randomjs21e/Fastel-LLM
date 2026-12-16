import 'package:fastel_core/fastel_core.dart';

import 'catalog/catalog.dart';

/// One curated model tier shown in the Recommended section.
///
/// The prototype ships three tiers: a small dense model for 4 GB phones, the
/// Edge0-8B sparse MoE for 8 GB phones / 16 GB laptops, and the 35B tier for
/// strong devices once its engine path lands.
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
    this.languages = const ['az', 'en'],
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
        isRecommended: true,
      );
}

const List<CuratedModel> kCuratedModels = [
  CuratedModel(
    tier: 'Kiçik',
    title: 'Gemma 3 4B',
    subtitle: '4 GB RAM-lı telefonlar və zəif kompüterlər üçün',
    fileName: 'gemma-3-4b-it-Q4_K_M.gguf',
    repoId: 'unsloth/gemma-3-4b-it-GGUF',
    author: 'unsloth',
    quant: 'Q4_K_M',
    bytes: 2489894016,
    parameters: 4000000000,
    architecture: 'gemma3',
    contextTrain: 131072,
    isMoe: false,
    available: true,
    ramGbMin: 4,
    storageGbMin: 3,
    description:
        'Çoxdilli danışıq, riyaziyyat və kod üçün yaxşı balans. '
        '4 GB RAM-lı cihazlarda rahat işləyir.',
    license: 'gemma-terms',
    languages: ['az', 'en', 'tr', 'ru'],
    downloadUrl:
        'https://huggingface.co/unsloth/gemma-3-4b-it-GGUF/resolve/main/gemma-3-4b-it-Q4_K_M.gguf',
  ),
  CuratedModel(
    tier: 'Orta',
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
    description:
        '8 milyard parametrli seyrək MoE (128 ekspert, top-8). '
        'Edge0 aşağı-RAM rejimi ilə 2 GB limitdə belə işləyir.',
    license: 'apache-2.0',
    languages: ['az', 'en'],
    downloadUrl:
        'https://huggingface.co/Proairos/Edge0-8B-A1B-preview-AideMemo-GGUF/resolve/main/edge0-recover-q4_k_m.gguf',
  ),
  CuratedModel(
    tier: 'Böyük',
    title: 'Edge0-35B-A3B',
    subtitle: '12+ GB RAM və ~25 GB boş yaddaş tələb edir',
    fileName: 'Edge0-35B-A3B-preview.gguf',
    repoId: 'Edge0/Edge0-35B-A3B-preview',
    author: 'Edge0',
    quant: 'Q4',
    bytes: 23000000000,
    parameters: 35000000000,
    architecture: 'edge0_35b',
    contextTrain: 131072,
    isMoe: true,
    available: false,
    ramGbMin: 12,
    storageGbMin: 25,
    description:
        '35 milyard parametrli A3B MoE. Güclü telefon və iş stansiyaları '
        'üçün növbəti mərhələdə əlavə olunacaq.',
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

  /// Best default model for this device. Only ships models that are actually
  /// usable now: Gemma 3 4B for < 8 GB RAM, Edge0-8B-A1B for 8 GB+.
  static CuratedModel recommended(DeviceProfile d) {
    final ram = ramGb(d);
    if (ram < 8) return kCuratedModels[0];
    if (ram >= 12 &&
        storageGb(d) >= 25 &&
        kCuratedModels[2].available) {
      return kCuratedModels[2];
    }
    return kCuratedModels[1];
  }

  static String recommendationReason(DeviceProfile d, CuratedModel m) {
    final ram = ramGb(d);
    final free = storageGb(d);
    if (!m.available) {
      return 'Bu model üçün Edge0-un 35B mühərriki və ~25 GB boş yaddaş lazımdır. '
          'Hazırda növbəti mərhələdədir.';
    }
    if (m.fileName == kCuratedModels[0].fileName) {
      if (ram < 4) {
        return 'Cihazın RAM-ı azdır; model işləyə bilər, amma yavaş olacaq.';
      }
      return '$ram GB RAM üçün ən rahat və etibarlı seçimdir. '
          'Riyaziyyat, kod və danışıqda yaxşı nəticə verir.';
    }
    if (m.fileName == kCuratedModels[1].fileName) {
      if (ram < 6) {
        return 'Bu cihazda 8B model üçün RAM kifayət etmir. '
            'Kiçik modeli seçmək daha doğrudur.';
      }
      if (ram < 8) {
        return '8B model işləyə bilər, amma yavaş və qeyri-sabit ola bilər. '
            'Əsas model kimi Gemma 4B daha yaxşıdır.';
      }
      if (ram < 12) {
        return '$ram GB RAM üçün yaxşı seçimdir. Edge0 aşağı-RAM rejimi '
            'modeli təxminən 2 GB limitlə işlədir.';
      }
      return 'Güclü cihazdır. Edge0-8B modeli aşağı-RAM rejimi ilə '
          'sürətli və sabit işləyir (2 GB limit tövsiyə olunur).';
    }
    // 35B
    if (ram < 12 || free < 25) {
      return 'Bu cihazda $ram GB RAM və $free GB boş yaddaş var; '
          '35B model üçün 12+ GB RAM və ~25 GB boş yer lazımdır.';
    }
    return 'Cihaz 35B üçün uyğundur; bu pillə növbəti mərhələdə aktivləşəcək.';
  }

  /// Plain-language verdict for the tier card.
  static String verdictLabel(DeviceProfile d, CuratedModel m) {
    if (!m.available) return 'Hazırlanır';
    final ram = ramGb(d);
    if (m.fileName == kCuratedModels[0].fileName) {
      return ram >= 4 ? 'Rahat işləyir' : 'Çətin işləyir';
    }
    if (m.fileName == kCuratedModels[1].fileName) {
      if (ram < 6) return 'Uyğun deyil';
      if (ram < 8) return 'Yavaş ola bilər';
      if (ram < 12) return 'Yaxşı işləyir';
      return 'Yaxşı işləyir · 2 GB limit';
    }
    return (ram >= 12 && storageGb(d) >= 25) ? 'Sərhəd' : 'Uyğun deyil';
  }

  /// Severity for the tier card verdict pill:
  /// 0 good, 1 warning, 2 bad, 3 upcoming/unavailable.
  static int verdictLevel(DeviceProfile d, CuratedModel m) {
    if (!m.available) return 3;
    final ram = ramGb(d);
    if (m.fileName == kCuratedModels[0].fileName) {
      return ram >= 4 ? 0 : 1;
    }
    if (m.fileName == kCuratedModels[1].fileName) {
      if (ram < 6) return 2;
      if (ram < 8) return 1;
      return 0;
    }
    return (ram >= 12 && storageGb(d) >= 25) ? 1 : 2;
  }

  static FitEstimate fit(DeviceProfile d, CuratedModel m) => Fit.estimate(
        fileBytes: m.bytes,
        isMoe: m.isMoe,
        device: d,
        context: 4096,
      );
}
