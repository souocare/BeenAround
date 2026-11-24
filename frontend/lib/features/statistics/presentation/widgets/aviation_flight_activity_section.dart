import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/aviation_flight_activity_cubit.dart';
import '../../application/aviation_flight_activity_state.dart';
import '../../domain/aviation_flight_activity.dart';
import '../../domain/statistics_repository.dart';

class AviationFlightActivitySection extends StatelessWidget {
  const AviationFlightActivitySection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AviationFlightActivityCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _FlightActivityContent(),
    );
  }
}

class _FlightActivityContent extends StatelessWidget {
  const _FlightActivityContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<
      AviationFlightActivityCubit,
      AviationFlightActivityState
    >(
      builder: (context, state) {
        if (state.isLoading && state.activity == null) {
          return const AppLoadingState(message: 'Loading flight activity...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load flight activity.',
            onRetry: context.read<AviationFlightActivityCubit>().refresh,
          );
        }

        final activity = state.activity;

        if (activity == null) {
          return const AppLoadingState(message: 'Loading flight activity...');
        }

        return _FlightActivityLoaded(activity: activity);
      },
    );
  }
}

class _FlightActivityLoaded extends StatelessWidget {
  const _FlightActivityLoaded({required this.activity});

  final AviationFlightActivity activity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FLIGHT ACTIVITY',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 18),
        if (activity.isEmpty)
          const _EmptyFlightActivity()
        else
          _FlightActivityYears(activity: activity),
      ],
    );
  }
}

class _EmptyFlightActivity extends StatelessWidget {
  const _EmptyFlightActivity();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.bar_chart_rounded,
            size: 34,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 14),
          Text(
            'No flight activity yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add completed flights to see your annual aviation activity.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _FlightActivityYears extends StatelessWidget {
  const _FlightActivityYears({required this.activity});

  final AviationFlightActivity activity;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var index = 0; index < activity.years.length; index++) ...[
          if (index > 0) const SizedBox(height: 12),
          _FlightActivityYearCard(
            year: activity.years[index],
            maxAnnualFlights: activity.maxAnnualFlights,
          ),
        ],
      ],
    );
  }
}

class _FlightActivityYearCard extends StatelessWidget {
  const _FlightActivityYearCard({
    required this.year,
    required this.maxAnnualFlights,
  });

  final AviationActivityYear year;
  final int maxAnnualFlights;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final progress = maxAnnualFlights == 0
        ? 0.0
        : (year.flights / maxAnnualFlights).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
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
              Text(
                '${year.year}',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                '${year.flights} ${year.flights == 1 ? 'flight' : 'flights'}',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 9,
              backgroundColor: colors.surfaceContainerHighest,
              valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
            ),
          ),

          const SizedBox(height: 18),

          Text(
            _formatDistance(year.distanceKm),
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),

          if (!year.hasCompleteDistanceCoverage) ...[
            const SizedBox(height: 5),
            Text(
              'Distance available for '
              '${year.flightsWithDistance} of ${year.flights} flights',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _formatDistance(double distanceKm) {
  final rounded = distanceKm.round();

  final formatted = rounded.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  return '$formatted km';
}
