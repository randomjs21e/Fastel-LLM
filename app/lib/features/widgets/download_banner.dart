import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/catalog/downloads.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';
import '../../core/util/format.dart';

/// Persistent download strip shown on every tab, so a model keeps downloading
/// while the user chats or browses the catalogue.
class DownloadBanner extends StatelessWidget {
  const DownloadBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final task = state.downloads.active;
    if (task == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final s = context.s;
    final running = task.state == DownloadState.running;
    final failed = task.state == DownloadState.failed;
    final done = task.state == DownloadState.done;

    if (!running && !failed && !done) return const SizedBox.shrink();

    final color = done
        ? FastelPalette.success
        : failed
            ? FastelPalette.danger
            : FastelPalette.primary;

    final status = done
        ? s.catalogInstalled
        : failed
            ? s.error
            : '${(task.progress * 100).round()} % · '
                '${formatBytes(task.bytesPerSecond)}/s';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: theme.colorScheme.outline)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
      child: Row(
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : failed
                    ? Icons.error_outline_rounded
                    : Icons.downloading_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  task.variant.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: FastelText.mono.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: running ? task.progress : 1,
                    minHeight: 4,
                    color: color,
                    backgroundColor:
                        theme.colorScheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  failed
                      ? (task.error ?? s.error)
                      : '$status · ${formatBytes(task.received)} / '
                          '${formatBytes(task.total)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 10.5,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (running)
            IconButton(
              tooltip: s.catalogCancel,
              onPressed: state.downloads.cancel,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded),
            )
          else
            IconButton(
              tooltip: s.close,
              onPressed: state.downloads.clearFinished,
              iconSize: 18,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
    );
  }
}