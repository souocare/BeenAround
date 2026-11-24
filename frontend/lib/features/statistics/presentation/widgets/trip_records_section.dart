import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/trip_records_cubit.dart';
import '../../application/trip_records_state.dart';

import '../../domain/statistics_repository.dart';
import '../../domain/trip_records.dart';

import 'trip_record_card.dart';
import 'trip_record_date_formatter.dart';

class TripRecordsSection extends StatelessWidget {
  const TripRecordsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) =>
          TripRecordsCubit(repository: context.read<StatisticsRepository>())
            ..load(),
      child: const _TripRecordsContent(),
    );
  }
}

class _TripRecordsContent extends StatelessWidget {
  const _TripRecordsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TripRecordsCubit, TripRecordsState>(
      builder: (context, state) {
        if (state.isLoading && state.records == null) {
          return const AppLoadingState(message: 'Loading Trip records...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load Trip records.',
            onRetry: context.read<TripRecordsCubit>().refresh,
          );
        }

        final records = state.records;

        if (records == null) {
          return const AppLoadingState(message: 'Loading Trip records...');
        }

        return _TripRecordsLoaded(records: records);
      },
    );
  }
}

class _TripRecordsLoaded extends StatelessWidget {
  const _TripRecordsLoaded({required this.records});

  final TripRecords records;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRIP RECORDS',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        if (records.isEmpty)
          const _EmptyTripRecords()
        else
          _TripRecordsGrid(records: records),
      ],
    );
  }
}

class _EmptyTripRecords extends StatelessWidget {
  const _EmptyTripRecords();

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
            Icons.emoji_events_outlined,
            size: 34,
            color: colors.onSurfaceVariant,
          ),

          const SizedBox(height: 14),

          Text(
            'No Trip records yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Add dates, destinations or completed flights '
            'to your Trips to discover personal records.',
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

class _TripRecordsGrid extends StatelessWidget {
  const _TripRecordsGrid({required this.records});

  final TripRecords records;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[];

    final longest = records.longestTrip;

    if (longest != null) {
      cards.add(
        TripRecordCard(
          title: 'LONGEST TRIP',
          icon: Icons.schedule_rounded,
          tripName: longest.tripName,
          value: _formatDays(longest.durationDays),
          dateLabel: TripRecordDateFormatter.formatExactRange(
            context,
            startedOn: longest.startedOn,
            endedOn: longest.endedOn,
          ),
        ),
      );
    }

    final shortest = records.shortestTrip;

    if (shortest != null) {
      cards.add(
        TripRecordCard(
          title: 'SHORTEST TRIP',
          icon: Icons.timelapse_rounded,
          tripName: shortest.tripName,
          value: _formatDays(shortest.durationDays),
          dateLabel: TripRecordDateFormatter.formatExactRange(
            context,
            startedOn: shortest.startedOn,
            endedOn: shortest.endedOn,
          ),
        ),
      );
    }

    final mostCountries = records.mostCountriesTrip;

    if (mostCountries != null) {
      cards.add(
        TripRecordCard(
          title: 'MOST COUNTRIES',
          icon: Icons.public_rounded,
          tripName: mostCountries.tripName,
          value: _formatCount(
            mostCountries.count,
            singular: 'country',
            plural: 'countries',
          ),
          dateLabel: TripRecordDateFormatter.formatPartialDate(
            context,
            date: mostCountries.startedOn,
            precision: mostCountries.startedOnPrecision,
          ),
        ),
      );
    }

    final mostFlights = records.mostFlownFlightsTrip;

    if (mostFlights != null) {
      cards.add(
        TripRecordCard(
          title: 'MOST FLOWN FLIGHTS',
          icon: Icons.flight_takeoff_rounded,
          tripName: mostFlights.tripName,
          value: _formatCount(
            mostFlights.count,
            singular: 'flight',
            plural: 'flights',
          ),
          dateLabel: TripRecordDateFormatter.formatPartialDate(
            context,
            date: mostFlights.startedOn,
            precision: mostFlights.startedOnPrecision,
          ),
        ),
      );
    }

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

String _formatDays(int days) {
  return days == 1 ? '1 day' : '$days days';
}

String _formatCount(
  int count, {
  required String singular,
  required String plural,
}) {
  return '$count ${count == 1 ? singular : plural}';
}
