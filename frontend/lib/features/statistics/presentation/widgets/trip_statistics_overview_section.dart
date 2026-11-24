import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/trip_statistics_overview_cubit.dart';
import '../../application/trip_statistics_overview_state.dart';
import '../../domain/statistics_repository.dart';
import '../../domain/trip_statistics_overview.dart';

import 'trip_statistics_metric_card.dart';

class TripStatisticsOverviewSection extends StatelessWidget {
  const TripStatisticsOverviewSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => TripStatisticsOverviewCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _TripStatisticsOverviewContent(),
    );
  }
}

class _TripStatisticsOverviewContent extends StatelessWidget {
  const _TripStatisticsOverviewContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<
      TripStatisticsOverviewCubit,
      TripStatisticsOverviewState
    >(
      builder: (context, state) {
        if (state.isLoading && state.overview == null) {
          return const AppLoadingState(message: 'Loading Trip statistics...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load Trip statistics.',
            onRetry: context.read<TripStatisticsOverviewCubit>().refresh,
          );
        }

        final overview = state.overview;

        if (overview == null) {
          return const AppLoadingState(message: 'Loading Trip statistics...');
        }

        return _TripStatisticsOverviewLoaded(overview: overview);
      },
    );
  }
}

class _TripStatisticsOverviewLoaded extends StatelessWidget {
  const _TripStatisticsOverviewLoaded({required this.overview});

  final TripStatisticsOverview overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRIP OVERVIEW',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        if (overview.isEmpty)
          const _EmptyTripStatistics()
        else
          _TripStatisticsGrid(overview: overview),
      ],
    );
  }
}

class _EmptyTripStatistics extends StatelessWidget {
  const _EmptyTripStatistics();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Icon(
            Icons.luggage_outlined,
            size: 38,
            color: colors.onSurfaceVariant,
          ),

          const SizedBox(height: 16),

          Text(
            'No Trips yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Create a Trip to start organizing your travel history.',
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

class _TripStatisticsGrid extends StatelessWidget {
  const _TripStatisticsGrid({required this.overview});

  final TripStatisticsOverview overview;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      TripStatisticsMetricCard(
        title: 'Total Trips',
        value: overview.totalTrips,
        icon: Icons.luggage_outlined,
      ),

      TripStatisticsMetricCard(
        title: 'Dated Trips',
        value: overview.datedTrips,
        icon: Icons.calendar_month_outlined,
      ),

      TripStatisticsMetricCard(
        title: 'Countries across Trips',
        value: overview.countriesAcrossTrips,
        icon: Icons.public_rounded,
      ),

      TripStatisticsMetricCard(
        title: 'Trips with Flights',
        value: overview.tripsWithFlights,
        icon: Icons.flight_takeoff_rounded,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;

        final columns = constraints.maxWidth < 320 ? 1 : 2;

        final cardWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }
}
