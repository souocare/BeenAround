import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/statistics_timeline.dart';

class TripActivityChart extends StatelessWidget {
  const TripActivityChart({required this.years, super.key});

  final List<StatisticsTimelineYear> years;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final maxTrips = years.fold<int>(
      0,
      (maximum, year) => math.max(maximum, year.trips),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var index = 0; index < years.length; index++) ...[
            _TripActivityYearRow(
              year: years[index].year,
              trips: years[index].trips,
              maxTrips: maxTrips,
            ),

            if (index < years.length - 1) const SizedBox(height: 18),
          ],
        ],
      ),
    );
  }
}

class _TripActivityYearRow extends StatelessWidget {
  const _TripActivityYearRow({
    required this.year,
    required this.trips,
    required this.maxTrips,
  });

  final int year;
  final int trips;
  final int maxTrips;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = maxTrips == 0 ? 0.0 : trips / maxTrips;

    return Semantics(
      label: '$year: $trips ${trips == 1 ? 'Trip' : 'Trips'}',
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(
              '$year',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: LinearProgressIndicator(
                key: Key('tripActivityBar_$year'),
                value: progress,
                minHeight: 12,
                backgroundColor: colors.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
              ),
            ),
          ),

          const SizedBox(width: 12),

          SizedBox(
            width: 34,
            child: Text(
              '$trips',
              textAlign: TextAlign.end,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
