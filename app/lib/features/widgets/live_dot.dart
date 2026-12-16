import 'package:material_ui/material_ui.dart';

import '../../core/theme/palette.dart';

/// A quiet status dot used in the chat header and the model sheet.
class LiveDot extends StatelessWidget {
  const LiveDot({super.key, this.active = true, this.size = 7});

  final bool active;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = active ? FastelPalette.success : FastelPalette.muted;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }
}
