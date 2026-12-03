import 'package:flutter/material.dart';

import '../../app/theme/app_brand.dart';
import 'beenaround_logo.dart';

/// Displays the official BeenAround logo and wordmark.
///
/// Supports horizontal navigation headers and vertical identity layouts.
/// Falls back to a compact logo when horizontal space is limited.
class BeenAroundWordmark extends StatelessWidget {
  const BeenAroundWordmark({
    this.logoSize = 32,
    this.fontSize = 24,
    this.spacing = 10,
    this.axis = Axis.horizontal,
    super.key,
  }) : assert(logoSize > 0),
       assert(fontSize > 0),
       assert(spacing >= 0);

  final double logoSize;
  final double fontSize;
  final double spacing;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final wordmark = Text(
      AppBrand.name,
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppBrand.wordmarkStyle(context, fontSize: fontSize),
    );

    return Semantics(
      label: AppBrand.name,
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth <= 0) {
            return const SizedBox.shrink();
          }

          final effectiveLogoSize = constraints.maxWidth < logoSize
              ? constraints.maxWidth
              : logoSize;

          final logo = BeenAroundLogo(size: effectiveLogoSize);

          if (axis == Axis.vertical) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                logo,
                SizedBox(height: spacing),
                wordmark,
              ],
            );
          }

          final minimumWordmarkWidth = logoSize + spacing + fontSize * 3;

          if (constraints.maxWidth < minimumWordmarkWidth) {
            return logo;
          }

          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              logo,
              SizedBox(width: spacing),
              Flexible(child: wordmark),
            ],
          );
        },
      ),
    );
  }
}
