import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/statistics_timeline.dart';
import 'statistics_tab_selector.dart';

enum TravelTimelineMetric { newCountries, newCities, flights, trips }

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
      TravelTimelineMetric.newCountries => 'Countries',
      TravelTimelineMetric.newCities => 'Cities',
      TravelTimelineMetric.flights => 'Flights',
      TravelTimelineMetric.trips => 'Trips',
    };
  }

  String _descriptionFor(TravelTimelineMetric metric) {
    return switch (metric) {
      TravelTimelineMetric.newCountries => 'New countries visited each year',
      TravelTimelineMetric.newCities => 'New cities visited each year',
      TravelTimelineMetric.flights => 'Flights completed each year',
      TravelTimelineMetric.trips => 'Trips starting each year',
    };
  }

  int _valueFor(StatisticsTimelineYear year, TravelTimelineMetric metric) {
    return switch (metric) {
      TravelTimelineMetric.newCountries => year.newCountries,
      TravelTimelineMetric.newCities => year.newCities,
      TravelTimelineMetric.flights => year.flights,
      TravelTimelineMetric.trips => year.trips,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final years = widget.timeline.years.toList()
      ..sort((a, b) => b.year.compareTo(a.year));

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
        StatisticsTabSelector<TravelTimelineMetric>(
          tabs: const [
            StatisticsTab(
              value: TravelTimelineMetric.newCountries,
              label: 'Countries',
            ),
            StatisticsTab(
              value: TravelTimelineMetric.newCities,

              label: 'Cities',
            ),
            StatisticsTab(
              value: TravelTimelineMetric.flights,
              label: 'Flights',
            ),
            StatisticsTab(value: TravelTimelineMetric.trips, label: 'Trips'),
          ],
          selected: _selectedMetric,
          onChanged: (metric) {
            setState(() {
              _selectedMetric = metric;
            });
          },
        ),

        const SizedBox(height: 14),

        Text(
          _descriptionFor(_selectedMetric),
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 24),

        LayoutBuilder(
          builder: (context, constraints) {
            const itemWidth = 54.0;
            const spacing = 12.0;

            final minimumWidth = years.length * (itemWidth + spacing);

            final chartWidth = math.max(constraints.maxWidth, minimumWidth);

            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: chartWidth,
                height: 224,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final year in years)
                      SizedBox(
                        width: itemWidth,
                        child: _YearBar(
                          year: year.year,
                          value: _valueFor(year, _selectedMetric),
                          maximum: maxValue,
                          color: colors.primary,
                          onBarColor: colors.onPrimary,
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
    required this.onBarColor,
    required this.reduceMotion,
    required this.metricLabel,
  });

  final int year;
  final int value;
  final int maximum;
  final Color color;
  final Color onBarColor;
  final bool reduceMotion;
  final String metricLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    const maxBarHeight = 168.0;
    const minimumPositiveHeight = 34.0;

    final ratio = maximum > 0 ? value / maximum : 0.0;

    final barHeight = value == 0
        ? 0.0
        : math.max(minimumPositiveHeight, maxBarHeight * ratio);

    return Semantics(
      label: '$year: $value $metricLabel',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          SizedBox(
            height: maxBarHeight,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: value == 0
                  ? Text(
                      '0',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  : AnimatedContainer(
                      key: Key('timelineBar_$year'),
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                      width: 42,
                      height: barHeight,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(9),
                        ),
                      ),
                      child: Text(
                        '$value',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: onBarColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
            ),
          ),

          const SizedBox(height: 12),

          Text(
            '$year',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
