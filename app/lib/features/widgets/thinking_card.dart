import 'package:material_ui/material_ui.dart';

import '../../core/theme/palette.dart';

class ThinkingCard extends StatefulWidget {
  const ThinkingCard({
    super.key,
    required this.thinking,
    this.active = false,
  });

  final String thinking;
  final bool active;

  @override
  State<ThinkingCard> createState() => _ThinkingCardState();
}

class _ThinkingCardState extends State<ThinkingCard> {
  late bool _expanded = widget.active;

  @override
  void didUpdateWidget(covariant ThinkingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      _expanded = true;
    } else if (!widget.active && oldWidget.active) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.thinking
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final accent = widget.active ? context.accentInk : context.sub;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          color: context.fill.withValues(alpha: context.isDark ? 0.45 : 0.65),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: widget.active
                ? context.accentInk.withValues(alpha: 0.35)
                : context.line,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.psychology_alt_outlined, size: 16, color: accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          widget.active
                              ? 'Düşünür...'
                              : 'Fikirləmə prosesi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                      ),
                      if (widget.active) ...[
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: context.accentInk,
                          ),
                        ),
                      ] else if (words > 0) ...[
                        Text(
                          '$words söz',
                          style: TextStyle(fontSize: 10.5, color: context.sub),
                        ),
                        const SizedBox(width: 4),
                      ],
                      const SizedBox(width: 4),
                      Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 17,
                        color: context.sub,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_expanded && widget.thinking.isNotEmpty) ...[
              Divider(height: 1, color: context.line.withValues(alpha: 0.7)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 240),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 10),
                  child: SelectableText(
                    widget.thinking,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      fontStyle: FontStyle.italic,
                      color: context.sub,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
