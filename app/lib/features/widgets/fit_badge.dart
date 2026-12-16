import 'package:material_ui/material_ui.dart';

import '../../core/catalog/catalog.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/fastel_theme.dart';
import '../../core/theme/palette.dart';

Color fitColor(BuildContext context, FitVerdict verdict) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (verdict) {
    FitVerdict.comfortable => FastelPalette.success,
    FitVerdict.good => FastelPalette.primary,
    FitVerdict.borderline => FastelPalette.accent,
    FitVerdict.unsupported => FastelPalette.danger,
    FitVerdict.unknown => dark ? FastelPalette.muted : const Color(0xFF526071),
  };
}

String fitLabel(BuildContext context, FitVerdict verdict) {
  final s = context.s;
  return switch (verdict) {
    FitVerdict.comfortable => s.fitComfortable,
    FitVerdict.good => s.fitGood,
    FitVerdict.borderline => s.fitBorderline,
    FitVerdict.unsupported => s.fitUnsupported,
    FitVerdict.unknown => s.fitUnknown,
  };
}

/// A pill stating whether a model runs on this device, with a status dot.
class FitBadge extends StatelessWidget {
  const FitBadge({
    super.key,
    required this.verdict,
    this.compact = false,
  });

  final FitVerdict verdict;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = fitColor(context, verdict);
    final text = fitLabel(context, verdict);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 9 : 12,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 11 : 12,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Color speedColor(BuildContext context, SpeedClass speed) => switch (speed) {
      SpeedClass.fast => FastelPalette.success,
      SpeedClass.ok => FastelPalette.primary,
      SpeedClass.slow => FastelPalette.accent,
      SpeedClass.verySlow => FastelPalette.danger,
    };

String speedLabel(BuildContext context, SpeedClass speed) {
  final s = context.s;
  return switch (speed) {
    SpeedClass.fast => s.speedFast,
    SpeedClass.ok => s.speedOk,
    SpeedClass.slow => s.speedSlow,
    SpeedClass.verySlow => s.speedVerySlow,
  };
}

/// Expected tokens per second, in the monospace metric face.
class SpeedBadge extends StatelessWidget {
  const SpeedBadge({
    super.key,
    required this.speed,
    required this.min,
    required this.max,
  });

  final SpeedClass speed;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final color = speedColor(context, speed);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.speed_rounded, size: 15, color: color),
        const SizedBox(width: 5),
        Text(
          context.s.speedEstimate(min, max),
          style: FastelText.mono.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

/// Small, quiet label/value pair used for model and runtime metrics.
class StatPill extends StatelessWidget {
  const StatPill({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.color,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: accent),
            const SizedBox(width: 7),
          ],
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: FastelText.mono.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                label.toUpperCase(),
                style: FastelText.overline.copyWith(
                  fontSize: 9,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tiny metadata chip ("MoE", "140 languages", "apache-2.0").
class MetaChip extends StatelessWidget {
  const MetaChip({
    super.key,
    required this.text,
    this.icon,
    this.color,
  });

  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: tint),
            const SizedBox(width: 4),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: tint,
            ),
          ),
        ],
      ),
    );
  }
}
