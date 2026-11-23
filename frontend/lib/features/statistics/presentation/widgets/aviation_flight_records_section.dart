import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/aviation_flight_records_cubit.dart';
import '../../application/aviation_flight_records_state.dart';
import '../../domain/aviation_flight_records.dart';
import '../../domain/statistics_repository.dart';

import 'aviation_flight_record_card.dart';

class AviationFlightRecordsSection extends StatelessWidget {
  const AviationFlightRecordsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AviationFlightRecordsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _AviationFlightRecordsContent(),
    );
  }
}

class _AviationFlightRecordsContent extends StatelessWidget {
  const _AviationFlightRecordsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AviationFlightRecordsCubit, AviationFlightRecordsState>(
      builder: (context, state) {
        if (state.isLoading && state.records == null) {
          return const AppLoadingState(message: 'Loading flight records...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load flight records.',
            onRetry: context.read<AviationFlightRecordsCubit>().refresh,
          );
        }

        final records = state.records;

        if (records == null) {
          return const AppLoadingState(message: 'Loading flight records...');
        }

        return _AviationFlightRecordsLoaded(records: records);
      },
    );
  }
}

class _AviationFlightRecordsLoaded extends StatelessWidget {
  const _AviationFlightRecordsLoaded({required this.records});

  final AviationFlightRecords records;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'FLIGHT RECORDS',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        if (records.isEmpty)
          const _EmptyFlightRecords()
        else
          _FlightRecordsGrid(records: records),
      ],
    );
  }
}

class _EmptyFlightRecords extends StatelessWidget {
  const _EmptyFlightRecords();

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
          Icon(Icons.flight_outlined, size: 34, color: colors.onSurfaceVariant),

          const SizedBox(height: 14),

          Text(
            'No flight records yet',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),

          const SizedBox(height: 8),

          Text(
            'Add completed flights to discover your personal flight records.',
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

class _FlightRecordsGrid extends StatelessWidget {
  const _FlightRecordsGrid({required this.records});

  final AviationFlightRecords records;

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      AviationFlightRecordCard(
        title: 'LONGEST FLIGHT',
        icon: Icons.flight_takeoff_rounded,
        record: records.longestFlight,
        value: records.longestFlight == null
            ? null
            : _formatDistance(records.longestFlight!.distanceKm),
      ),

      AviationFlightRecordCard(
        title: 'SHORTEST FLIGHT',
        icon: Icons.flight_land_rounded,
        record: records.shortestFlight,
        value: records.shortestFlight == null
            ? null
            : _formatDistance(records.shortestFlight!.distanceKm),
      ),

      AviationFlightRecordCard(
        title: 'LONGEST FLIGHT TIME',
        icon: Icons.schedule_rounded,
        record: records.longestFlightTime,
        value: records.longestFlightTime == null
            ? null
            : _formatDuration(records.longestFlightTime!.durationMinutes),
      ),

      AviationFlightRecordCard(
        title: 'SHORTEST FLIGHT TIME',
        icon: Icons.timelapse_rounded,
        record: records.shortestFlightTime,
        value: records.shortestFlightTime == null
            ? null
            : _formatDuration(records.shortestFlightTime!.durationMinutes),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 600 ? 1 : 2;
        const spacing = 12.0;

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

String _formatDistance(double distanceKm) {
  final rounded = distanceKm.round();

  final formatted = rounded.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );

  return '$formatted km';
}

String _formatDuration(int durationMinutes) {
  final hours = durationMinutes ~/ 60;
  final minutes = durationMinutes % 60;

  if (hours == 0) {
    return '${minutes}m';
  }

  if (minutes == 0) {
    return '${hours}h';
  }

  return '${hours}h ${minutes}m';
}
