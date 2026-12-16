import 'package:material_ui/material_ui.dart';

import '../../core/theme/palette.dart';

/// Three softly pulsing dots shown while the model is producing its first
/// token. Deliberately cheap: one controller, no layout thrash.
class StreamDots extends StatefulWidget {
  const StreamDots({super.key, this.color, this.size = 6});

  final Color? color;
  final double size;

  @override
  State<StreamDots> createState() => _StreamDotsState();
}

class _StreamDotsState extends State<StreamDots>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? FastelPalette.primary;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final phase = (_controller.value + i * 0.18) % 1.0;
            final wave = phase < 0.5 ? phase * 2 : (1 - phase) * 2;
            return Padding(
              padding: EdgeInsets.only(right: i == 2 ? 0 : widget.size * 0.8),
              child: Transform.translate(
                offset: Offset(0, -wave * widget.size * 0.7),
                child: Container(
                  width: widget.size,
                  height: widget.size,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.45 + wave * 0.55),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
