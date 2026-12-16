import 'package:flutter/widgets.dart';

/// Neutral desktop palette (Ollama-like charcoal, not pure-black mobile UI).
abstract final class FastelPalette {
  static const voidBg = Color(0xFF1C1C1C);
  static const surface = Color(0xFF161616);
  static const surfaceHigh = Color(0xFF262626);
  static const stroke = Color(0xFF343434);
  static const primary = Color(0xFFF2F2F2);
  static const secondary = Color(0xFFA3A3A3);
  static const accent = Color(0xFFE0B341);
  static const success = Color(0xFF10A37F);
  static const danger = Color(0xFFEF4444);
  static const text = Color(0xFFECECEC);
  static const muted = Color(0xFF9A9A9A);

  static const lightBg = Color(0xFFFFFFFF);
  static const lightText = Color(0xFF0D0D0D);

  static const streamGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFF2F2F2), Color(0xFFA3A3A3)],
  );

  static const avatarGradients = <List<Color>>[
    [Color(0xFF525252), Color(0xFF262626)],
    [Color(0xFF404040), Color(0xFF171717)],
    [Color(0xFF737373), Color(0xFF404040)],
    [Color(0xFF2F2F2F), Color(0xFF0D0D0D)],
  ];
}
