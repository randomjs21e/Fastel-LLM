import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/downloads.dart';
import '../../core/catalog/model_store.dart';
import '../../core/device_advisor.dart';
import '../../core/platform/app_paths.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';

/// Model library: device summary, the three recommended tiers, and every
/// installed GGUF file (including files copied into the models folder by hand).
class ModelsScreen extends StatelessWidget {
  const ModelsScreen({super.key, this.visible = true});

  final bool visible;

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

    return Scaffold(
      backgroundColor: FastelPalette.voidBg,
      appBar: AppBar(
        title: const Text('Modellər'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              try {
                await AppPaths.openModelsFolder();
              } catch (_) {}
            },
            icon: const Icon(Icons.folder_open_rounded, size: 18),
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
                  _DeviceCard(
                    device: device,
                    recommended: recommended,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Text(
                        'TÖVSİYƏ OLUNAN MODELLƏR',
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 1.1,
                          fontWeight: FontWeight.w700,
                          color: FastelPalette.muted,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${DeviceAdvisor.ramGb(device)} GB RAM-a görə',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: FastelPalette.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (final model in kCuratedModels) ...[
                    _TierCard(
                      model: model,
                      state: state,
                      isRecommended: model.fileName == recommended.fileName,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (extra.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      'DİGƏR QURAŞDIRILMIŞ MODELLƏR',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                        color: FastelPalette.muted,
                      ),
                    ),
                    const SizedBox(height: 10),
                    for (final model in extra)
                      _InstalledRow(model: model, state: state),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Bütün modellər cihazınızda saxlanılır və offline işləyir. '
                    'Yeni GGUF faylını modellər qovluğuna atsanız, avtomatik görünəcək.',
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

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device, required this.recommended});

  final DeviceProfile device;
  final CuratedModel recommended;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: FastelPalette.surfaceHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: FastelPalette.stroke),
            ),
            child: const Icon(Icons.laptop_rounded, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DeviceAdvisor.deviceTitle(device),
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                Text(
                  DeviceAdvisor.deviceSummary(device),
                  style: theme.textTheme.bodySmall?.copyWith(color: FastelPalette.muted),
                ),
                const SizedBox(height: 6),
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

  Color get _color => switch (level) {
        0 => FastelPalette.success,
        1 => FastelPalette.accent,
        2 => FastelPalette.danger,
        _ => FastelPalette.muted,
      };

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.40)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final device = state.device;
    final installed = _installed;
    final loaded = state.chat.model?.fileName == model.fileName;
    final fit = DeviceAdvisor.fit(device, model);
    final verdict = DeviceAdvisor.verdictLabel(device, model);
    final verdictLevel = DeviceAdvisor.verdictLevel(device, model);
    final task = _download;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isRecommended
              ? FastelPalette.primary.withValues(alpha: 0.45)
              : FastelPalette.stroke,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: FastelPalette.surfaceHigh,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: FastelPalette.stroke),
                ),
                child: Text(
                  model.tier.substring(0, 1),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 12),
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
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (isRecommended) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: FastelPalette.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Text(
                              'TÖVSİYƏ',
                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      model.subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(color: FastelPalette.muted),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _VerdictPill(label: verdict, level: verdictLevel),
                        _Fact(icon: Icons.memory_rounded, text: model.tier),
                        _Fact(icon: Icons.sd_storage_outlined, text: '${formatBytes(model.bytes)} disk'),
                        _Fact(icon: Icons.speed_rounded, text: '${model.ramGbMin}+ GB RAM'),
                        _Fact(
                          icon: Icons.auto_graph_rounded,
                          text: '~${fit.tokensPerSecondMin}–${fit.tokensPerSecondMax} tok/s (təxmini)',
                        ),
                        if (model.isMoe)
                          const _Fact(icon: Icons.bolt_rounded, text: 'MoE'),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            DeviceAdvisor.recommendationReason(device, model),
            style: theme.textTheme.bodySmall?.copyWith(
              color: FastelPalette.muted,
              height: 1.45,
            ),
          ),
          if (task != null && task.state == DownloadState.running) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: task.progress, minHeight: 5),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '${(task.progress * 100).round()}% · '
                  '${formatBytes(task.received)} / ${formatBytes(task.total)}',
                  style: FastelText.mono.copyWith(fontSize: 11, color: FastelPalette.muted),
                ),
                const Spacer(),
                TextButton(
                  onPressed: state.downloads.cancel,
                  child: const Text('Ləğv et'),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              if (installed != null) ...[
                if (loaded)
                  FilledButton.icon(
                    onPressed: () => state.selectTab(0),
                    icon: const Icon(Icons.chat_bubble_rounded, size: 17),
                    label: const Text('Söhbətə keç'),
                  )
                else
                  FilledButton.icon(
                    onPressed: () => state.openModel(installed),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Aç və söhbətə başla'),
                  ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _confirmDelete(context, installed),
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  label: const Text('Sil'),
                ),
              ] else if (!model.available)
                OutlinedButton(
                  onPressed: null,
                  child: const Text('Hazırlanır'),
                )
              else if (task != null && task.state == DownloadState.failed)
                FilledButton.icon(
                  onPressed: () => _startDownload(context),
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Yenidən yüklə'),
                )
              else
                FilledButton.icon(
                  onPressed: state.downloads.isBusy
                      ? null
                      : () => _startDownload(context),
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: Text('Yüklə (${formatBytes(model.bytes)})'),
                ),
              const Spacer(),
              if (installed != null)
                Text(
                  'Quraşdırılıb',
                  style: FastelText.mono.copyWith(
                    fontSize: 11,
                    color: FastelPalette.success,
                  ),
                ),
            ],
          ),
          if (task != null && task.state == DownloadState.failed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      Icons.error_outline_rounded,
                      size: 15,
                      color: FastelPalette.danger,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _shortError(task.error),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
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
        token: state.settings.hfToken.trim().isEmpty ? null : state.settings.hfToken.trim(),
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Yükləmə başlamadı: $e')),
        );
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, InstalledModel model) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Model silinsin?'),
        content: Text('"${model.displayName}" cihazdan silinəcək. '
            'İstəsəniz sonra yenidən yükləyə bilərsiniz.'),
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
    if (state.chat.model?.fileName == model.fileName) {
      await state.chat.unload();
    }
    await state.store.remove(model);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${model.displayName} silindi')),
      );
    }
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: FastelPalette.surfaceHigh,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: FastelPalette.muted),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 10.5, color: FastelPalette.muted),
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
    final loaded = state.chat.model?.fileName == model.fileName;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: FastelPalette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: FastelPalette.stroke),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: FastelPalette.surfaceHigh,
            child: Text(
              model.displayName.isEmpty ? '?' : model.displayName[0].toUpperCase(),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  model.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${model.quant} · ${formatBytes(model.bytes)}'
                  '${model.architecture.isNotEmpty ? ' · ${model.architecture}' : ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11,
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
            iconSize: 18,
            onPressed: () async {
              if (state.chat.model?.fileName == model.fileName) {
                await state.chat.unload();
              }
              await state.store.remove(model);
            },
            icon: const Icon(Icons.delete_outline_rounded, color: FastelPalette.muted),
          ),
        ],
      ),
    );
  }
}
