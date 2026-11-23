import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/aviation_overview_cubit.dart';
import '../../application/aviation_overview_state.dart';
import '../../domain/aviation_overview.dart';
import '../../domain/statistics_overview.dart';
import '../../domain/statistics_repository.dart';

import 'aviation_metric_card.dart';

class AviationOverviewSection extends StatelessWidget {
  const AviationOverviewSection({required this.summary, super.key});

  final StatisticsOverviewSummary summary;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AviationOverviewCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: _AviationOverviewContent(summary: summary),
    );
  }
}

class _AviationOverviewContent extends StatelessWidget {
  const _AviationOverviewContent({required this.summary});

  final StatisticsOverviewSummary summary;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AviationOverviewCubit, AviationOverviewState>(
      builder: (context, state) {
        if (state.isLoading && state.overview == null) {
          return const AppLoadingState(
            message: 'Loading aviation statistics...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ?? 'Unable to load aviation statistics.',
            onRetry: context.read<AviationOverviewCubit>().refresh,
          );
        }

        final aviation = state.overview;

        if (aviation == null) {
          return const AppLoadingState();
        }

        return _AviationMetrics(summary: summary, aviation: aviation);
      },
    );
  }
}

class _AviationMetrics extends StatelessWidget {
  const _AviationMetrics({required this.summary, required this.aviation});

  final StatisticsOverviewSummary summary;
  final AviationOverview aviation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final flights = summary.flights;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'AVIATION OVERVIEW',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        LayoutBuilder(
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
                  child: AviationMetricCard(
                    icon: Icons.flight_takeoff_rounded,
                    label: 'Flights Taken',
                    value: '$flights',
                  ),
                ),

                SizedBox(
                  width: cardWidth,
                  child: AviationMetricCard(
                    icon: Icons.route_rounded,
                    label: 'Distance Flown',
                    value: summary.flightsWithDistance == 0
                        ? '—'
                        : '${_formatDistance(summary.distanceKm)} km',
                    subtitle: _coverageSubtitle(
                      covered: summary.flightsWithDistance,
                      total: flights,
                    ),
                  ),
                ),

                SizedBox(
                  width: cardWidth,
                  child: AviationMetricCard(
                    icon: Icons.schedule_rounded,
                    label: 'Flight Time',
                    value: aviation.hasFlightTime
                        ? _formatFlightTime(aviation.flightTimeMinutes)
                        : '—',
                    subtitle: _coverageSubtitle(
                      covered: aviation.flightsWithDuration,
                      total: flights,
                    ),
                  ),
                ),

                SizedBox(
                  width: cardWidth,
                  child: AviationMetricCard(
                    icon: Icons.local_airport_rounded,
                    label: 'Airports Used',
                    value: '${aviation.airportsUsed}',
                  ),
                ),

                SizedBox(
                  width: cardWidth,
                  child: AviationMetricCard(
                    icon: Icons.airlines_rounded,
                    label: 'Airlines Flown',
                    value: '${aviation.airlinesFlown}',
                  ),
                ),

                SizedBox(
                  width: cardWidth,
                  child: AviationMetricCard(
                    icon: Icons.alt_route_rounded,
                    label: 'Routes Flown',
                    value: '${aviation.routesFlown}',
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

String _formatFlightTime(int totalMinutes) {
  final hours = totalMinutes ~/ 60;
  final minutes = totalMinutes % 60;

  if (hours == 0) {
    return '${minutes}m';
  }

  if (minutes == 0) {
    return '${hours}h';
  }

  return '${hours}h ${minutes}m';
}

String _formatDistance(double distanceKm) {
  final rounded = distanceKm.round();

  final digits = rounded.toString();

  return digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
}

String? _coverageSubtitle({required int covered, required int total}) {
  if (total == 0) {
    return null;
  }

  if (covered >= total) {
    return null;
  }

  if (covered == 0) {
    return 'No flight data available';
  }

  return 'Based on $covered of $total flights';
}
