import 'package:flutter/widgets.dart';

/// Displays the official BeenAround application logo.
class BeenAroundLogo extends StatelessWidget {
  const BeenAroundLogo({super.key, this.size = 96}) : assert(size > 0);

  static const String assetPath = 'assets/branding/logo_beenaround_compact.png';

  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'BeenAround logo',
    );
  }
}
