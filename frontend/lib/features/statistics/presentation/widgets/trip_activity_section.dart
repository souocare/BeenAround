import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/statistics_timeline_cubit.dart';
import '../../application/statistics_timeline_state.dart';

import '../../domain/statistics_repository.dart';
import '../../domain/statistics_timeline.dart';

import 'trip_activity_chart.dart';

class TripActivitySection extends StatelessWidget {
  const TripActivitySection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => StatisticsTimelineCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _TripActivityContent(),
    );
  }
}

class _TripActivityContent extends StatelessWidget {
  const _TripActivityContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsTimelineCubit, StatisticsTimelineState>(
      builder: (context, state) {
        if (state.isLoading && state.timeline == null) {
          return const AppLoadingState(message: 'Loading Trip activity...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load Trip activity.',
            onRetry: context.read<StatisticsTimelineCubit>().refresh,
          );
        }

        final timeline = state.timeline;

        if (timeline == null) {
          return const AppLoadingState(message: 'Loading Trip activity...');
        }

        return _TripActivityLoaded(timeline: timeline);
      },
    );
  }
}

class _TripActivityLoaded extends StatelessWidget {
  const _TripActivityLoaded({required this.timeline});

  final StatisticsTimeline timeline;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final tripYears = timeline.years.where((year) => year.trips > 0).toList()
      ..sort((a, b) => a.year.compareTo(b.year));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRIP ACTIVITY',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 8),

        Text(
          'Trips by recorded starting year',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 18),

        if (tripYears.isEmpty)
          const _EmptyTripActivity()
        else
          TripActivityChart(years: tripYears),
      ],
    );
  }
}

class _EmptyTripActivity extends StatelessWidget {
  const _EmptyTripActivity();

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
            Icons.calendar_month_outlined,
            size: 34,
            color: colors.onSurfaceVariant,
          ),

          const SizedBox(height: 14),

          Text(
            'No dated Trip activity yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Add a starting date to your Trips '
            'to see how they are distributed over time.',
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
