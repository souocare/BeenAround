import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/aviation_rankings_cubit.dart';
import '../../application/aviation_rankings_state.dart';
import '../../domain/aviation_rankings.dart';
import '../../domain/statistics_repository.dart';

import 'aviation_ranking_cards.dart';

class AviationRankingsSection extends StatelessWidget {
  const AviationRankingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => AviationRankingsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _AviationRankingsContent(),
    );
  }
}

class _AviationRankingsContent extends StatelessWidget {
  const _AviationRankingsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AviationRankingsCubit, AviationRankingsState>(
      builder: (context, state) {
        if (state.isLoading && state.rankings == null) {
          return const AppLoadingState(message: 'Loading aviation rankings...');
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load aviation rankings.',
            onRetry: context.read<AviationRankingsCubit>().refresh,
          );
        }

        final rankings = state.rankings;

        if (rankings == null) {
          return const AppLoadingState(message: 'Loading aviation rankings...');
        }

        return _AviationRankingsLoaded(rankings: rankings);
      },
    );
  }
}

class _AviationRankingsLoaded extends StatelessWidget {
  const _AviationRankingsLoaded({required this.rankings});

  final AviationRankings rankings;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AviationAirportRankingCard(airports: rankings.airports),

        const SizedBox(height: 36),

        AviationAirlineRankingCard(airlines: rankings.airlines),

        const SizedBox(height: 36),

        AviationRouteRankingCard(routes: rankings.routes),
      ],
    );
  }
}
