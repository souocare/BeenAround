import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/statistics_timeline.dart';

enum TravelTimelineMetric { newCountries, flights, trips }

class TravelTimelineChart extends StatefulWidget {
  const TravelTimelineChart({required this.timeline, super.key});

  final StatisticsTimeline timeline;

  @override
  State<TravelTimelineChart> createState() => _TravelTimelineChartState();
}

class _TravelTimelineChartState extends State<TravelTimelineChart> {
  TravelTimelineMetric _selectedMetric = TravelTimelineMetric.newCountries;

  String _labelFor(TravelTimelineMetric metric) {
    return switch (metric) {
      TravelTimelineMetric.newCountries => 'New Countries',
      TravelTimelineMetric.flights => 'Flights',
      TravelTimelineMetric.trips => 'Trips',
    };
  }

  int _valueFor(StatisticsTimelineYear year, TravelTimelineMetric metric) {
    return switch (metric) {
      TravelTimelineMetric.newCountries => year.newCountries,
      TravelTimelineMetric.flights => year.flights,
      TravelTimelineMetric.trips => year.trips,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final years = widget.timeline.years;

    if (years.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Text(
            'Your travel activity will appear here.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final maxValue = years.fold<int>(
      0,
      (maximum, year) => math.max(maximum, _valueFor(year, _selectedMetric)),
    );

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // --------------------------------------------------
        // Metric selection
        // --------------------------------------------------
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<TravelTimelineMetric>(
            segments: const [
              ButtonSegment(
                value: TravelTimelineMetric.newCountries,
                label: Text('New Countries'),
              ),
              ButtonSegment(
                value: TravelTimelineMetric.flights,
                label: Text('Flights'),
              ),
              ButtonSegment(
                value: TravelTimelineMetric.trips,
                label: Text('Trips'),
              ),
            ],
            selected: {_selectedMetric},
            onSelectionChanged: (selection) {
              setState(() {
                _selectedMetric = selection.first;
              });
            },
          ),
        ),

        const SizedBox(height: 28),

        // --------------------------------------------------
        // Annual chart
        // --------------------------------------------------
        LayoutBuilder(
          builder: (context, constraints) {
            const barWidth = 48.0;
            const spacing = 12.0;

            final chartWidth = math.max(
              constraints.maxWidth,
              years.length * (barWidth + spacing),
            );

            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: chartWidth,
                height: 230,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final year in years)
                      SizedBox(
                        width: barWidth,
                        child: _YearBar(
                          year: year.year,
                          value: _valueFor(year, _selectedMetric),
                          maximum: maxValue,
                          color: colors.primary,
                          reduceMotion: reduceMotion,
                          metricLabel: _labelFor(_selectedMetric),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _YearBar extends StatelessWidget {
  const _YearBar({
    required this.year,
    required this.value,
    required this.maximum,
    required this.color,
    required this.reduceMotion,
    required this.metricLabel,
  });

  final int year;
  final int value;
  final int maximum;
  final Color color;
  final bool reduceMotion;
  final String metricLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    const maxBarHeight = 150.0;

    final ratio = maximum > 0 ? value / maximum : 0.0;

    final barHeight = maxBarHeight * ratio;

    return Semantics(
      label: '$year: $value $metricLabel',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            '$value',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          SizedBox(
            height: maxBarHeight,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedContainer(
                key: Key('timelineBar_$year'),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                width: 30,
                height: barHeight,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(7),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 10),

          Text(
            '$year',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
