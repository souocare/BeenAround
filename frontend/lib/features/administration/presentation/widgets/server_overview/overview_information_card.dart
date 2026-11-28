import 'package:flutter/material.dart';

import '../../../../../app/theme/app_tokens.dart';

/// Groups related administrative information rows in a themed card.
class OverviewInformationCard extends StatelessWidget {
  const OverviewInformationCard({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < children.length; index++) ...[
            if (index > 0) const Divider(height: 1),

            children[index],
          ],
        ],
      ),
    );
  }
}

/// Displays a label and its corresponding administrative value.
///
/// Narrow layouts and larger text scales use a vertical arrangement.
/// Values remain visible without truncation.
///
/// Non-interactive rows expose their label and value as a single
/// semantic unit. Selectable values preserve their native semantics.
class OverviewInformationRow extends StatelessWidget {
  const OverviewInformationRow({
    required this.label,
    required this.value,
    this.stacked = false,
    this.selectable = false,
    super.key,
  });

  final String label;
  final String value;

  /// Forces a vertical arrangement regardless of available width.
  final bool stacked;

  /// Allows technical values, such as migration revisions, to be copied.
  final bool selectable;

  static const _minimumInteractiveHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final labelStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    final valueStyle = theme.textTheme.bodyMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );

    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;

          final useStackedLayout =
              stacked || constraints.maxWidth < 280 * textScale;

          final labelWidget = Text(label, style: labelStyle);

          final alignment = useStackedLayout ? TextAlign.start : TextAlign.end;

          final valueWidget = selectable
              ? _buildSelectableValue(
                  context,
                  style: valueStyle,
                  alignment: alignment,
                )
              : Text(value, textAlign: alignment, style: valueStyle);

          if (useStackedLayout) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                labelWidget,

                const SizedBox(height: AppSpacing.xs),

                valueWidget,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 2, child: labelWidget),

              const SizedBox(width: AppSpacing.md),

              Expanded(flex: 3, child: valueWidget),
            ],
          );
        },
      ),
    );

    if (selectable) {
      return content;
    }

    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label, $value',
      child: content,
    );
  }

  Widget _buildSelectableValue(
    BuildContext context, {
    required TextStyle? style,
    required TextAlign alignment,
  }) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(style);

    final painter = TextPainter(
      text: TextSpan(text: 'Ag', style: effectiveStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );

    final lineHeight = painter.preferredLineHeight;

    painter.dispose();

    final minimumLines = (_minimumInteractiveHeight / lineHeight)
        .ceil()
        .clamp(1, 48)
        .toInt();

    return SelectableText(
      value,
      textAlign: alignment,
      style: style,
      minLines: minimumLines,
      maxLines: null,
    );
  }
}
