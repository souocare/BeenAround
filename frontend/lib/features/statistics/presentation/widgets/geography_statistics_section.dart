import 'package:flutter/material.dart';

import '../../domain/statistics_overview.dart';

import 'geography_continent_list.dart';

class GeographyStatisticsSection extends StatelessWidget {
  const GeographyStatisticsSection({required this.overview, super.key});

  final StatisticsOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final exploration = overview.exploration;
    final summary = overview.summary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeading(title: 'GEOGRAPHIC EXPLORATION'),

        const SizedBox(height: 18),

        _WorldCoverageCard(coverage: exploration.world),

        const SizedBox(height: 36),

        _SectionHeading(title: 'YOUR GEOGRAPHY'),

        const SizedBox(height: 16),

        _GeographyMetrics(summary: summary),

        const SizedBox(height: 36),

        _SectionHeading(title: 'CONTINENTAL EXPLORATION'),

        const SizedBox(height: 18),

        GeographyContinentList(continents: exploration.continents),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _WorldCoverageCard extends StatelessWidget {
  const _WorldCoverageCard({required this.coverage});

  final GeographicCoverage coverage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = coverage.total > 0
        ? (coverage.explored / coverage.total).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.public_rounded, color: colors.primary, size: 24),

              const SizedBox(width: 10),

              Text(
                'YOUR WORLD',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            ],
          ),

          const SizedBox(height: 28),

          Center(
            child: Column(
              children: [
                Text(
                  '${coverage.explored} / ${coverage.total}',
                  key: const Key('geographyWorldCoverage'),
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                  ),
                ),

                const SizedBox(height: 6),

                Text(
                  'Countries and territories explored',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 26),

          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: LinearProgressIndicator(
              key: const Key('geographyWorldProgress'),
              value: progress,
              minHeight: 12,
              backgroundColor: colors.primary.withValues(alpha: 0.12),
              color: colors.primary,
            ),
          ),

          const SizedBox(height: 14),

          Center(
            child: Text(
              '${coverage.percentage.toStringAsFixed(1)}% explored',
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GeographyMetrics extends StatelessWidget {
  const _GeographyMetrics({required this.summary});

  final StatisticsOverviewSummary summary;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 600 ? 2 : 3;
        const spacing = 12.0;

        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            SizedBox(
              width: cardWidth,
              child: _GeographyMetricCard(
                icon: Icons.public_outlined,
                label: 'Countries',
                value: summary.countries,
              ),
            ),

            SizedBox(
              width: cardWidth,
              child: _GeographyMetricCard(
                icon: Icons.location_city_outlined,
                label: 'Cities',
                value: summary.cities,
              ),
            ),

            SizedBox(
              width: cardWidth,
              child: _GeographyMetricCard(
                icon: Icons.language_outlined,
                label: 'Continents',
                value: summary.continents,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _GeographyMetricCard extends StatelessWidget {
  const _GeographyMetricCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      constraints: const BoxConstraints(minHeight: 136),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 23, color: colors.primary),

          const SizedBox(height: 16),

          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$value',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),

          const SizedBox(height: 6),

          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
