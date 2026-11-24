import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/trip_insights_cubit.dart';
import '../../application/trip_insights_state.dart';

import '../../domain/statistics_repository.dart';
import '../../domain/trip_insights.dart';

import 'trip_insights_formatter.dart';
import 'trip_insights_metric_card.dart';

class TripInsightsSection extends StatelessWidget {
  const TripInsightsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          TripInsightsCubit(repository: context.read<StatisticsRepository>())
            ..load(),
      child: const _TripInsightsContent(),
    );
  }
}

class _TripInsightsContent extends StatelessWidget {
  const _TripInsightsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TripInsightsCubit, TripInsightsState>(
      builder: (context, state) {
        if (state.isLoading && state.insights == null) {
          return const AppLoadingState(message: 'Loading Trip insights...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load Trip insights.',
            onRetry: context.read<TripInsightsCubit>().refresh,
          );
        }

        final insights = state.insights;

        if (insights == null) {
          return const AppLoadingState(message: 'Loading Trip insights...');
        }

        return _TripInsightsLoaded(insights: insights);
      },
    );
  }
}

class _TripInsightsLoaded extends StatelessWidget {
  const _TripInsightsLoaded({required this.insights});

  final TripInsights insights;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRIP INSIGHTS',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        _TripInsightsGrid(insights: insights),
      ],
    );
  }
}

class _TripInsightsGrid extends StatelessWidget {
  const _TripInsightsGrid({required this.insights});

  final TripInsights insights;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      TripInsightsMetricCard(
        title: 'Countries per Trip',
        value: TripInsightsFormatter.formatAverage(
          insights.averageCountriesPerTrip,
        ),
        icon: Icons.public_rounded,
      ),

      TripInsightsMetricCard(
        title: 'Flights per Trip',
        value: TripInsightsFormatter.formatAverage(
          insights.averageFlightsPerTrip,
        ),
        icon: Icons.flight_takeoff_rounded,
      ),

      TripInsightsMetricCard(
        title: 'Trips Without Dates',
        value: '${insights.tripsWithoutDates}',
        icon: Icons.event_busy_outlined,
      ),

      TripInsightsMetricCard(
        title: 'Trips with Completed Flights',
        value: '${insights.tripsWithCompletedFlights}',
        icon: Icons.flight_land_rounded,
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
