import 'package:flutter/material.dart';

/// Typography used exclusively for the BeenAround visual identity.
abstract final class AppBrand {
  static const String name = 'BeenAround';

  static const String fontFamily = 'Manrope';

  static TextStyle wordmarkStyle(
    BuildContext context, {
    required double fontSize,
  }) {
    return TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      fontVariations: const [FontVariation('wght', 800)],
      letterSpacing: -fontSize * 0.045,
      height: 1.15,
      color: Theme.of(context).colorScheme.onSurface,
    );
  }
}
