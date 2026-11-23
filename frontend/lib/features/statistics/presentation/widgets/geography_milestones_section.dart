import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/geography_milestones_cubit.dart';
import '../../application/geography_milestones_state.dart';
import '../../domain/geography_milestones.dart';
import '../../domain/statistics_repository.dart';

import 'geography_milestone_card.dart';

/// Independent Geographic Milestones section.
///
/// A failure here must not hide geographic coverage or rankings.
class GeographyMilestonesSection extends StatelessWidget {
  const GeographyMilestonesSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => GeographyMilestonesCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _GeographyMilestonesContent(),
    );
  }
}

class _GeographyMilestonesContent extends StatelessWidget {
  const _GeographyMilestonesContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<GeographyMilestonesCubit, GeographyMilestonesState>(
      builder: (context, state) {
        if (state.isLoading && state.milestones == null) {
          return const AppLoadingState(
            message: 'Loading geographic milestones...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ?? 'Unable to load geographic milestones.',
            onRetry: context.read<GeographyMilestonesCubit>().refresh,
          );
        }

        final milestones = state.milestones;

        if (milestones == null) {
          return const AppLoadingState(
            message: 'Loading geographic milestones...',
          );
        }

        return _MilestonesContent(milestones: milestones);
      },
    );
  }
}

class _MilestonesContent extends StatelessWidget {
  const _MilestonesContent({required this.milestones});

  final GeographyMilestones milestones;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final cards = <Widget>[
      GeographyMilestoneCard<CountryMilestoneDestination>(
        title: 'FIRST COUNTRY VISITED',
        icon: Icons.public_rounded,
        milestone: milestones.firstCountry,
        destinationName: (country) => country.countryName,
        destinationCountryCode: (country) => country.countryCode,
      ),

      GeographyMilestoneCard<CountryMilestoneDestination>(
        title: 'LATEST NEW COUNTRY',
        icon: Icons.auto_awesome_rounded,
        milestone: milestones.latestNewCountry,
        destinationName: (country) => country.countryName,
        destinationCountryCode: (country) => country.countryCode,
      ),

      GeographyMilestoneCard<CityMilestoneDestination>(
        title: 'FIRST CITY VISITED',
        icon: Icons.location_on_rounded,
        milestone: milestones.firstCity,
        destinationName: (city) => city.cityName,
        destinationSubtitle: (city) => city.countryName,
        destinationCountryCode: (city) => city.countryCode,
      ),

      GeographyMilestoneCard<CityMilestoneDestination>(
        title: 'LATEST NEW CITY',
        icon: Icons.location_city_rounded,
        milestone: milestones.latestNewCity,
        destinationName: (city) => city.cityName,
        destinationCountryCode: (city) => city.countryCode,
        destinationSubtitle: (city) => city.countryName,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'GEOGRAPHIC MILESTONES',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
          ),
        ),

        const SizedBox(height: 18),

        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth < 700 ? 1 : 2;

            const spacing = 12.0;

            final cardWidth =
                (constraints.maxWidth - spacing * (columns - 1)) / columns;

            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in cards)
                  SizedBox(width: cardWidth, child: card),
              ],
            );
          },
        ),
      ],
    );
  }
}
