import 'package:flutter/material.dart';

import '../../domain/statistics_overview.dart';

/// Displays geographic exploration progress for each continent.
///
/// Coverage values are calculated by the backend.
class GeographyContinentList extends StatelessWidget {
  const GeographyContinentList({required this.continents, super.key});

  final List<ContinentCoverage> continents;

  @override
  Widget build(BuildContext context) {
    if (continents.isEmpty) {
      return Text(
        'No continental coverage data available.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }

    // Display the most explored continents first.
    //
    // Sorting a copy preserves the original API response.
    final sortedContinents = [...continents]
      ..sort((a, b) {
        final percentageComparison = b.percentage.compareTo(a.percentage);

        if (percentageComparison != 0) {
          return percentageComparison;
        }

        return a.name.compareTo(b.name);
      });

    return Column(
      children: [
        for (var index = 0; index < sortedContinents.length; index++) ...[
          if (index > 0) const SizedBox(height: 22),
          _ContinentProgressRow(continent: sortedContinents[index]),
        ],
      ],
    );
  }
}

class _ContinentProgressRow extends StatelessWidget {
  const _ContinentProgressRow({required this.continent});

  final ContinentCoverage continent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = continent.total > 0
        ? (continent.explored / continent.total).clamp(0.0, 1.0)
        : 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                continent.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),

            const SizedBox(width: 12),

            Text(
              '${continent.percentage.toStringAsFixed(1)}%',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            key: Key('continentProgress_${continent.name}'),
            value: progress,
            minHeight: 10,
            backgroundColor: colors.primary.withValues(alpha: 0.12),
            color: colors.primary,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          '${continent.explored} of ${continent.total} countries and territories',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
