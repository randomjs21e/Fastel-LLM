import 'package:fastel_core/fastel_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/catalog.dart';
import '../../core/catalog/model_store.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';
import 'fit_badge.dart';
import 'model_avatar.dart';

/// Bottom sheet listing every installed GGUF.
///
/// Used from the chat header, the empty state and the settings screen so the
/// "which model am I talking to" question always has one answer.
Future<void> showModelPicker(BuildContext context) async {
  if (Theme.of(context).platform == TargetPlatform.windows) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Theme.of(dialogContext).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: const SizedBox(width: 580, child: _ModelPickerContent()),
      ),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    builder: (sheetContext) {
      final s = sheetContext.s;
      final liveState = AppScope.of(sheetContext);
      final models = [
        for (final m in liveState.store.models)
          if (liveState.settings.showExperimental ||
              !ModelStore.isExperimentalModel(m))
            m,
      ];
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.72,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.pickModel,
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: s.manageModels,
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        liveState.selectTab(1);
                      },
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                  ],
                ),
              ),
              if (models.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.download_for_offline_outlined,
                        size: 40,
                        color: Theme.of(sheetContext)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        s.noInstalledModels,
                        style: Theme.of(sheetContext).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        s.chatEmptyBody,
                        textAlign: TextAlign.center,
                        style: Theme.of(sheetContext).textTheme.bodySmall
                            ?.copyWith(
                              color: Theme.of(sheetContext)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          liveState.selectTab(1);
                        },
                        icon: const Icon(Icons.memory_rounded),
                        label: Text(s.navModels),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                    itemCount: models.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final model = models[index];
                      return _PickerRow(
                        model: model,
                        selected: liveState.isModelActive(model),
                        device: liveState.device,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          liveState.openModel(model);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _ModelPickerContent extends StatelessWidget {
  const _ModelPickerContent();

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final liveState = AppScope.of(context);
    final models = [
      for (final m in liveState.store.models)
        if (liveState.settings.showExperimental ||
            !ModelStore.isExperimentalModel(m))
          m,
    ];
    final chat = liveState.chat;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.72,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.pickModel,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: s.manageModels,
                  onPressed: () {
                    Navigator.of(context).pop();
                    liveState.selectTab(1);
                  },
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
          ),
          if (models.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(s.noInstalledModels, textAlign: TextAlign.center),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: models.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (context, index) {
                  final model = models[index];
                  return _PickerRow(
                    model: model,
                    selected: liveState.isModelActive(model),
                    device: liveState.device,
                    onTap: () {
                      Navigator.of(context).pop();
                      liveState.openModel(model);
                    },
                  );
                },
              ),
            ),
          if (liveState.settings.apiEndpoints.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: Text(
                'API MODELLƏRİ',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w700,
                  color: FastelPalette.muted,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                children: [
                  for (final ep in liveState.settings.apiEndpoints)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.cloud_outlined, size: 20),
                      title: Text(
                        ep.displayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${ep.baseUrl}${ep.model.isNotEmpty ? ' · ${ep.model}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      trailing: chat.remoteEndpoint?.id == ep.id
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: FastelPalette.success,
                              size: 18,
                            )
                          : null,
                      onTap: () {
                        Navigator.of(context).pop();
                        liveState.connectRemoteEndpoint(ep);
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.model,
    required this.selected,
    required this.onTap,
    required this.device,
  });

  final InstalledModel model;
  final bool selected;
  final VoidCallback onTap;
  final DeviceProfile device;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final estimate = Fit.estimate(
      fileBytes: model.bytes,
      isMoe: Fit.isMoeArch(model.architecture),
      device: device,
    );

    return Material(
      color: selected
          ? FastelPalette.primary.withValues(alpha: 0.08)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              ModelAvatar(
                name: model.displayName,
                repoId: model.repoId,
                size: 40,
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
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (ModelStore.roleTag(model) != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        ModelStore.roleTag(model)!,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: ModelStore.isExperimentalModel(model)
                              ? FastelPalette.accent
                              : FastelPalette.success,
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      '${model.quant} · ${formatBytes(model.bytes)}',
                      style: FastelText.mono.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FitBadge(verdict: estimate.verdict, compact: true),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.chevron_right_rounded,
                size: 20,
                color: selected
                    ? FastelPalette.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
