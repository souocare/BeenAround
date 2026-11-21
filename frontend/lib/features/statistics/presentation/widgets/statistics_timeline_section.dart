import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/statistics_timeline_cubit.dart';
import '../../application/statistics_timeline_state.dart';
import '../../domain/statistics_repository.dart';

import 'travel_timeline_chart.dart';

class StatisticsTimelineSection extends StatelessWidget {
  const StatisticsTimelineSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => StatisticsTimelineCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _TimelineContent(),
    );
  }
}

class _TimelineContent extends StatelessWidget {
  const _TimelineContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsTimelineCubit, StatisticsTimelineState>(
      builder: (context, state) {
        if (state.isLoading && state.timeline == null) {
          return const SizedBox(
            height: 220,
            child: AppLoadingState(message: 'Loading travel activity...'),
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load travel activity.',
            onRetry: context.read<StatisticsTimelineCubit>().refresh,
          );
        }

        final timeline = state.timeline;

        if (timeline == null) {
          return const SizedBox(height: 220, child: AppLoadingState());
        }

        return TravelTimelineChart(timeline: timeline);
      },
    );
  }
}
