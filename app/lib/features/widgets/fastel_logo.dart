import 'package:material_ui/material_ui.dart';

import '../../core/theme/palette.dart';

/// The Fastel mark: a monochrome rounded square with a black "F" built from
/// three rounded stream bars. Minimal, high-contrast, ChatGPT-style.
// Logo widget (monochrome mark).
class FastelLogo extends StatelessWidget {
  const FastelLogo({super.key, this.size = 36, this.muted = false});

  final double size;

  /// Draw the mark as a quiet outline instead of the solid tile.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    if (muted) {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _FastelMarkPainter(muted: true)),
      );
    }
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: FastelPalette.primary,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: CustomPaint(painter: _FastelMarkPainter()),
      ),
    );
  }
}

class _FastelMarkPainter extends CustomPainter {
  const _FastelMarkPainter({this.muted = false});

  final bool muted;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = muted
          ? FastelPalette.muted.withValues(alpha: 0.75)
          : FastelPalette.voidBg
      ..style = PaintingStyle.fill;

    // Three bars: the stem and two arms of an "F", each with round caps.
    final barW = s * 0.115;
    final stemX = s * 0.27;
    final topY = s * 0.245;
    final midY = s * 0.455;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stemX, topY, barW, s * 0.51),
        Radius.circular(barW * 0.5),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stemX + barW * 0.25, topY, s * 0.45, barW),
        Radius.circular(barW * 0.5),
      ),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(stemX + barW * 0.25, midY, s * 0.33, barW),
        Radius.circular(barW * 0.5),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_FastelMarkPainter oldDelegate) =>
      oldDelegate.muted != muted;
}

/// Mark + wordmark, used in the rail and the empty chat state.
class FastelWordmark extends StatelessWidget {
  const FastelWordmark({
    super.key,
    this.logoSize = 34,
    this.textStyle,
  });

  final double logoSize;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = textStyle ??
        theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        );
    if (logoSize <= 0) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'Fastel LLM',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FastelLogo(size: logoSize),
        SizedBox(width: logoSize * 0.34),
        RichText(
          text: TextSpan(
            style: style,
            children: const [
              TextSpan(text: 'Fast'),
              TextSpan(
                text: 'LLM',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
