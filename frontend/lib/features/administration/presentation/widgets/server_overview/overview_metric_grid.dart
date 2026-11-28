import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';

/// Arranges server overview cards according to available content width.
///
/// Cards are allowed to grow vertically. Larger text scales reduce
/// the number of columns to preserve readability.
class OverviewMetricGrid extends StatelessWidget {
  const OverviewMetricGrid({
    required this.children,
    this.maxColumns = 4,
    super.key,
  }) : assert(maxColumns >= 1 && maxColumns <= 4);

  final List<Widget> children;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

        final effectiveWidth = constraints.maxWidth / math.max(1.0, textScale);

        final preferredColumns = switch (effectiveWidth) {
          < 320 => 1,
          < 600 => 2,
          < 900 => 3,
          _ => 4,
        };

        final columns = math.min(
          preferredColumns,
          math.min(maxColumns, children.length),
        );

        const spacing = AppSpacing.md;

        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: cardWidth, child: child),
          ],
        );
      },
    );
  }
}
