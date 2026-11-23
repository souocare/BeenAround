import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/geography_rankings_cubit.dart';
import '../../application/geography_rankings_state.dart';
import '../../domain/geography_rankings.dart';
import '../../domain/statistics_repository.dart';

import 'geography_ranking_card.dart';

/// Loads and presents the user's top visited countries and cities.
///
/// Rankings are independent from geographic coverage statistics.
class GeographyRankingsSection extends StatelessWidget {
  const GeographyRankingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => GeographyRankingsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _GeographyRankingsContent(),
    );
  }
}

class _GeographyRankingsContent extends StatelessWidget {
  const _GeographyRankingsContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<GeographyRankingsCubit, GeographyRankingsState>(
      builder: (context, state) {
        if (state.isLoading && state.rankings == null) {
          return const AppLoadingState(
            message: 'Loading geographic rankings...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ?? 'Unable to load geographic rankings.',
            onRetry: context.read<GeographyRankingsCubit>().refresh,
          );
        }

        final rankings = state.rankings;

        if (rankings == null) {
          return const AppLoadingState(
            message: 'Loading geographic rankings...',
          );
        }

        return _RankingsContent(rankings: rankings);
      },
    );
  }
}

class _RankingsContent extends StatelessWidget {
  const _RankingsContent({required this.rankings});

  final GeographyRankings rankings;

  @override
  Widget build(BuildContext context) {
    final countries = rankings.countries
        .map(
          (country) => GeographyRankingEntry(
            id: 'country_${country.countryCode}',
            name: country.countryName,
            countryCode: country.countryCode,
            visitCount: country.visitCount,
          ),
        )
        .toList(growable: false);

    final cities = rankings.cities
        .map(
          (city) => GeographyRankingEntry(
            id: 'city_${city.cityId}',
            name: city.cityName,
            countryCode: city.countryCode,
            subtitle: city.countryName,
            visitCount: city.visitCount,
          ),
        )
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GeographyRankingCard(
          title: 'MOST VISITED COUNTRIES',
          entries: countries,
          emptyMessage: 'No country visits recorded yet.',
        ),

        const SizedBox(height: 36),

        GeographyRankingCard(
          title: 'MOST VISITED CITIES',
          entries: cities,
          emptyMessage: 'No city visits recorded yet.',
        ),
      ],
    );
  }
}
