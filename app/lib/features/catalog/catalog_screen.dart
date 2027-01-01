import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/api/fastel_server_manager.dart';
import '../../core/api/remote_api.dart';
import '../../core/catalog/downloads.dart';
import '../../core/catalog/model_store.dart';
import '../../core/device_advisor.dart';
import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';
import '../widgets/app_toast.dart';

part 'link_api_widgets.dart';

/// Model library: device summary, language/type filters, recommended cards
/// (including uncensored variants) and every installed GGUF file.
class ModelsScreen extends StatefulWidget {
  const ModelsScreen({super.key, this.visible = true});

  final bool visible;

  @override
  State<ModelsScreen> createState() => _ModelsScreenState();
}

class _ModelsScreenState extends State<ModelsScreen> {
  String _filter = 'all';

  static const _filters = [
    ('all', 'Hamısı'),
    ('experimental', 'Experimental (CPU)'),
    ('uncensored', 'Sensorsuz'),
    ('fit', 'Cihazıma uyğun'),
    ('az', 'AZ'),
    ('tr', 'TR'),
    ('ru', 'RU'),
    ('en', 'EN'),
  ];

  bool _matches(DeviceProfile device, CuratedModel m) {
    switch (_filter) {
      case 'experimental':
        return m.architecture == 'bailingmoe3' ||
            m.fileName.toLowerCase().startsWith('edge0');
      case 'uncensored':
        return m.uncensored;
      case 'fit':
        return m.available && DeviceAdvisor.verdictLevel(device, m) != 2;
      case 'az':
      case 'tr':
      case 'ru':
      case 'en':
        return m.languages.contains(_filter);
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final theme = Theme.of(context);
    final device = state.device;
    final recommended = DeviceAdvisor.recommended(device);
    final curatedFiles = kCuratedModels.map((m) => m.fileName).toSet();
    final extra = state.store.models
        .where((m) => !curatedFiles.contains(m.fileName))
        .toList(growable: false);
    final showExperimental =
        state.settings.showExperimental || _filter == 'experimental';
    final isAndroid = device.platform == FastelPlatform.android;
    final installedFiles = state.store.models.map((m) => m.fileName).toSet();
    final models = kCuratedModels
        .where((m) {
          final experimental =
              m.architecture == 'bailingmoe3' ||
              m.fileName.toLowerCase().startsWith('edge0');
          if (experimental && !showExperimental) {
            return false;
          }
          // Local-only models (files that live on D:\Fastel\models, no download
          // URL) cannot be fetched on a phone; hide them on Android unless the
          // file is already on the device.
          if (isAndroid &&
              m.downloadUrl.isEmpty &&
              !installedFiles.contains(m.fileName)) {
            return false;
          }
          return _matches(device, m);
        })
        .toList();
    // Our own recommended model always comes first on mobile (and anywhere
    // else the recommended card is the first thing the user should see).
    final recIndex = models.indexWhere(
      (m) => m.fileName == recommended.fileName,
    );
    if (recIndex > 0) models.insert(0, models.removeAt(recIndex));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Modellər'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              try {
                await AppPaths.openModelsFolder();
              } catch (_) {}
            },
            icon: const Icon(Icons.folder_open_rounded, size: 17),
            label: const Text('Qovluq'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DeviceCard(device: device, recommended: recommended),
                  const SizedBox(height: 14),
                  _LinkApiSection(state: state),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final f in _filters)
                        _FilterChip(
                          label: f.$2,
                          selected: _filter == f.$1,
                          onTap: () => setState(() => _filter = f.$1),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'TÖVSİYƏ OLUNAN MODELLƏR',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.0,
                            fontWeight: FontWeight.w700,
                            color: FastelPalette.muted,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${models.length} model · ${DeviceAdvisor.ramGb(device)} GB RAM',
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: FastelPalette.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (models.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Bu filtrə uyğun model tapılmadı.',
                        style: TextStyle(
                          color: FastelPalette.muted,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  else
                    for (final model in models) ...[
                      _TierCard(
                        model: model,
                        state: state,
                        isRecommended: model.fileName == recommended.fileName,
                      ),
                      const SizedBox(height: 10),
                    ],
                  if (extra.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'DİGƏR QURAŞDIRILMIŞ MODELLƏR',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w700,
                        color: FastelPalette.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    for (final model in extra)
                      _InstalledRow(model: model, state: state),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Bütün modellər cihazınızda saxlanılır və offline işləyir. '
                    'Yükləmə Hugging Face-dən (və ya GitHub Release-dən) gedir; '
                    'yeni GGUF faylını modellər qovluğuna atsanız, avtomatik görünəcək.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: FastelPalette.muted,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? FastelPalette.primary.withValues(alpha: 0.12)
          : FastelPalette.surface,
      borderRadius: BorderRadius.circular(7),
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(7),
            border: Border.all(
              color: selected ? const Color(0xFF5A5A5A) : FastelPalette.stroke,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? FastelPalette.text : FastelPalette.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device, required this.recommended});

  final DeviceProfile device;
  final CuratedModel recommended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: FastelPalette.surfaceHigh,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: FastelPalette.stroke),
            ),
            child: const Icon(Icons.laptop_rounded, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DeviceAdvisor.deviceTitle(device),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  DeviceAdvisor.deviceSummary(device),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FastelPalette.muted,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Sizin üçün tövsiyə: ${recommended.title} — '
                  '${DeviceAdvisor.verdictLabel(device, recommended)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: FastelPalette.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VerdictPill extends StatelessWidget {
  const _VerdictPill({required this.label, required this.level});

  final String label;

  /// 0 good, 1 warning, 2 bad, 3 upcoming/unavailable.
  final int level;

  @override
  Widget build(BuildContext context) {
    final color = switch (level) {
      0 => FastelPalette.success,
      1 => FastelPalette.accent,
      2 => FastelPalette.danger,
      _ => FastelPalette.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _TierCard extends StatelessWidget {
  const _TierCard({
    required this.model,
    required this.state,
    required this.isRecommended,
  });

  final CuratedModel model;
  final AppState state;
  final bool isRecommended;

  InstalledModel? get _installed {
    for (final m in state.store.models) {
      if (m.fileName == model.fileName) return m;
    }
    return null;
  }

  DownloadTask? get _download {
    final task = state.downloads.active;
    if (task == null) return null;
    return task.variant.fileName == model.fileName ? task : null;
  }

  static String _licenseLabel(String license) => switch (license) {
    'gemma-terms' => 'Gemma Terms',
    'apache-2.0' => 'Apache-2.0',
    'llama3' => 'Llama 3',
    _ => license,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = state.device;
    final installed = _installed;
    final loaded = state.isFileActive(model.fileName);
    final serverKey = FastelServerProfiles.keyForFile(model.fileName);
    final serverStarting =
        serverKey != null &&
        state.serverLoading &&
        state.serverModelKey == serverKey;
    final fit = DeviceAdvisor.fit(device, model);
    final verdict = DeviceAdvisor.verdictLabel(device, model);
    final verdictLevel = DeviceAdvisor.verdictLevel(device, model);
    final task = _download;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isRecommended ? const Color(0xFF5A5A5A) : FastelPalette.stroke,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: FastelPalette.surfaceHigh,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: FastelPalette.stroke),
                ),
                child: Text(
                  model.title.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            model.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (isRecommended) ...[
                          const SizedBox(width: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: FastelPalette.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: const Text(
                              'TÖVSİYƏ',
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      model.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: FastelPalette.muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 5,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _VerdictPill(label: verdict, level: verdictLevel),
                        _Fact(icon: Icons.memory_rounded, text: model.tier),
                        _Fact(
                          icon: Icons.sd_storage_outlined,
                          text: formatBytes(model.bytes),
                        ),
                        _Fact(
                          icon: Icons.speed_rounded,
                          text: '${model.ramGbMin}+ GB RAM',
                        ),
                        _Fact(
                          icon: Icons.translate_rounded,
                          text: model.languages
                              .map((l) => l.toUpperCase())
                              .join(' · '),
                        ),
                        if (model.uncensored)
                          _Fact(
                            icon: Icons.lock_open_rounded,
                            text: 'Sensorsuz',
                            accent: FastelPalette.accent,
                          ),
                        if (model.isMoe)
                          const _Fact(icon: Icons.bolt_rounded, text: 'MoE'),
                        _Fact(
                          icon: Icons.balance_rounded,
                          text: _licenseLabel(model.license),
                        ),
                        _Fact(
                          icon: Icons.auto_graph_rounded,
                          text: model.measured
                              ? '~${fit.tokensPerSecondMin}–${fit.tokensPerSecondMax} tok/s (təxmini)'
                              : (model.available
                                    ? 'Sürət: ölçüləcək'
                                    : 'Hələ hazır deyil'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            DeviceAdvisor.recommendationReason(device, model),
            style: theme.textTheme.bodySmall?.copyWith(
              color: FastelPalette.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            model.downloadUrl.isEmpty
                ? 'Yerli Fastel faylı: ${model.fileName}'
                : 'Hugging Face: ${model.repoId}',
            style: FastelText.mono.copyWith(
              fontSize: 10.5,
              color: const Color(0xFF8A8A8A),
            ),
          ),
          if (task != null && task.state == DownloadState.running) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: task.progress,
                minHeight: 4,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  '${(task.progress * 100).round()}% · '
                  '${formatBytes(task.received)} / ${formatBytes(task.total)}',
                  style: FastelText.mono.copyWith(
                    fontSize: 10.5,
                    color: FastelPalette.muted,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: state.downloads.cancel,
                  child: const Text('Ləğv et'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (installed != null) ...[
                if (loaded)
                  FilledButton.icon(
                    onPressed: () => state.selectTab(0),
                    icon: const Icon(Icons.chat_bubble_rounded, size: 16),
                    label: const Text('Söhbətə keç'),
                  )
                else if (serverStarting)
                  FilledButton.icon(
                    onPressed: null,
                    icon: const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    label: Text('Yüklənir… ($serverKey)'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => state.openModel(installed),
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: const Text('Aç və söhbətə başla'),
                  ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context, installed),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(
                    installed.dirPath != null ? 'Siyahıdan çıxar' : 'Sil',
                  ),
                ),
              ] else if (!model.available)
                const OutlinedButton(onPressed: null, child: Text('Hazırlanır'))
              else if (model.downloadUrl.isEmpty)
                const OutlinedButton(
                  onPressed: null,
                  child: Text('Yerli fayl tapılmadı'),
                )
              else if (task != null && task.state == DownloadState.failed)
                FilledButton.icon(
                  onPressed: () => _startDownload(context),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Yenidən yüklə'),
                )
              else
                FilledButton.icon(
                  onPressed: state.downloads.isBusy
                      ? null
                      : () => _startDownload(context),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: Text('Yüklə (${formatBytes(model.bytes)})'),
                ),
              const Spacer(),
              if (installed != null)
                Text(
                  'Quraşdırılıb',
                  style: FastelText.mono.copyWith(
                    fontSize: 10.5,
                    color: FastelPalette.success,
                  ),
                ),
            ],
          ),
          if (task != null && task.state == DownloadState.failed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: FastelPalette.danger,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _shortError(task.error),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: FastelPalette.danger,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _shortError(String? error) {
    final raw = (error ?? '').trim();
    if (raw.isEmpty) return 'Yükləmə alınmadı';
    final firstLine = raw.split('\n').first.trim();
    final text = firstLine.isEmpty ? raw : firstLine;
    return text.length > 160 ? '${text.substring(0, 157)}…' : text;
  }

  Future<void> _startDownload(BuildContext context) async {
    final catalog = model.toCatalogModel();
    try {
      await state.downloads.start(
        catalog,
        catalog.variants.first,
        token: state.settings.hfToken.trim().isEmpty
            ? null
            : state.settings.hfToken.trim(),
      );
    } catch (e) {
      if (context.mounted) {
        showAppToast(
          context,
          'Yükləmə başlamadı: $e',
          icon: Icons.error_outline_rounded,
        );
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    InstalledModel model,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          model.dirPath != null ? 'Siyahıdan çıxarılsın?' : 'Model silinsin?',
        ),
        content: Text(
          model.dirPath != null
              ? '"${model.displayName}" modellər siyahısından çıxarılacaq, orijinal fayla toxunulmayacaq.'
              : '"${model.displayName}" cihazdan silinəcək. İstəsəniz sonra yenidən yükləyə bilərsiniz.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Ləğv et'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (state.isModelActive(model)) {
      if (FastelServerProfiles.keyForFile(model.fileName) != null) {
        await state.stopServer();
      } else {
        await state.chat.unload();
      }
    }
    await state.store.remove(model);
    if (context.mounted) {
      showAppToast(
        context,
        model.dirPath != null
            ? '${model.displayName} siyahıdan çıxarıldı'
            : '${model.displayName} silindi',
      );
    }
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.accent});

  final IconData icon;
  final String text;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final color = accent ?? FastelPalette.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: accent != null
            ? accent!.withValues(alpha: 0.10)
            : FastelPalette.surfaceHigh,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: accent != null
              ? accent!.withValues(alpha: 0.35)
              : FastelPalette.stroke,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

class _InstalledRow extends StatelessWidget {
  const _InstalledRow({required this.model, required this.state});

  final InstalledModel model;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loaded = state.isModelActive(model);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: FastelPalette.surfaceHigh,
            child: Text(
              model.displayName.isEmpty
                  ? '?'
                  : model.displayName[0].toUpperCase(),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  model.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${model.quant} · ${formatBytes(model.bytes)}'
                  '${model.architecture.isNotEmpty ? ' · ${model.architecture}' : ''}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: FastelPalette.muted,
                  ),
                ),
              ],
            ),
          ),
          if (loaded)
            TextButton(
              onPressed: () => state.selectTab(0),
              child: const Text('Açıqdır'),
            )
          else
            TextButton(
              onPressed: () => state.openModel(model),
              child: const Text('Aç'),
            ),
          IconButton(
            tooltip: 'Sil',
            iconSize: 16,
            onPressed: () async {
              if (state.isModelActive(model)) {
                if (FastelServerProfiles.keyForFile(model.fileName) != null) {
                  await state.stopServer();
                } else {
                  await state.chat.unload();
                }
              }
              await state.store.remove(model);
            },
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: FastelPalette.muted,
            ),
          ),
        ],
      ),
    );
  }
}
