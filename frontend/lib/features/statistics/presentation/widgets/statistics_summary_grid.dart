import 'package:flutter/material.dart';

import '../../domain/statistics_overview.dart';

/// Displays the main personal travel indicators.
///
/// Values are provided by the backend Statistics API.
/// No domain aggregation is performed in this widget.
class StatisticsSummaryGrid extends StatelessWidget {
  const StatisticsSummaryGrid({required this.summary, super.key});

  final StatisticsOverviewSummary summary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 600;

        final columns = isCompact ? 2 : 4;
        const spacing = 12.0;

        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: cardWidth,
              child: _StatisticCard(
                icon: Icons.location_city_rounded,
                label: 'Cities',
                value: _formatInteger(summary.cities),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _StatisticCard(
                icon: Icons.flight_rounded,
                label: 'Flights',
                value: _formatInteger(summary.flights),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _StatisticCard(
                icon: Icons.luggage_rounded,
                label: 'Trips',
                value: _formatInteger(summary.trips),
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _StatisticCard(
                icon: Icons.route_rounded,
                label: 'Distance flown',
                value: _formatInteger(summary.distanceKm.round()),
                unit: 'km',
                subtitle: _distanceSubtitle(summary),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _distanceSubtitle(StatisticsOverviewSummary summary) {
    if (summary.flights == 0) {
      return 'Estimated distance';
    }

    if (summary.flightsWithDistance < summary.flights) {
      return 'Estimated · ${summary.flightsWithDistance}'
          ' of ${summary.flights} flights';
    }

    return 'Estimated distance';
  }

  /// Format numbers without requiring an additional dependency.
  ///
  /// Example:
  /// 1234567 -> 1,234,567
  static String _formatInteger(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();

    for (var index = 0; index < digits.length; index++) {
      if (index > 0 && (digits.length - index) % 3 == 0) {
        buffer.write(',');
      }

      buffer.write(digits[index]);
    }

    return buffer.toString();
  }
}

class _StatisticCard extends StatelessWidget {
  const _StatisticCard({
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      constraints: const BoxConstraints(minHeight: 150),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 23, color: colors.primary),

          const SizedBox(height: 18),

          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  value,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),

                if (unit != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    unit!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 4),

          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),

          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
