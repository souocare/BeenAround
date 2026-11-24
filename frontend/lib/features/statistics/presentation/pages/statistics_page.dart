import 'package:beenaround/features/statistics/presentation/widgets/aviation_flight_activity_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_flight_records_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_overview_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/aviation_rankings_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_milestones_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_personal_details_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_rankings_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_summary_grid.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_tab_selector.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_timeline_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/statistics_highlights_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/geography_statistics_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_activity_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_insights_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_records_section.dart';
import 'package:beenaround/features/statistics/presentation/widgets/trip_statistics_overview_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/widgets/app_error_state.dart';
import '../../../../app/widgets/app_loading_state.dart';

import '../../application/statistics_overview_cubit.dart';
import '../../application/statistics_overview_state.dart';
import '../../domain/statistics_repository.dart';

import '../widgets/world_exploration_card.dart';

enum _StatisticsSection { overview, geography, aviation, trips }

class StatisticsPage extends StatelessWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => StatisticsOverviewCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: const _StatisticsView(),
    );
  }
}

class _StatisticsView extends StatefulWidget {
  const _StatisticsView();

  @override
  State<_StatisticsView> createState() => _StatisticsViewState();
}

class _StatisticsViewState extends State<_StatisticsView> {
  _StatisticsSection _selectedSection = _StatisticsSection.overview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return CustomScrollView(
      slivers: [
        // --------------------------------------------------
        // Page header
        // --------------------------------------------------
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Statistics',
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
                ),

                const SizedBox(height: 6),

                Text(
                  'Your world, by the numbers.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),

        // --------------------------------------------------
        // Sticky navigation
        // --------------------------------------------------
        SliverPersistentHeader(
          pinned: true,
          delegate: _StatisticsStickyHeaderDelegate(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            child: StatisticsTabSelector<_StatisticsSection>(
              tabs: const [
                StatisticsTab(
                  value: _StatisticsSection.overview,
                  label: 'Overview',
                ),
                StatisticsTab(
                  value: _StatisticsSection.geography,
                  label: 'Geography',
                ),
                StatisticsTab(
                  value: _StatisticsSection.aviation,
                  label: 'Aviation',
                ),
                StatisticsTab(value: _StatisticsSection.trips, label: 'Trips'),
              ],
              selected: _selectedSection,
              onChanged: (section) {
                setState(() {
                  _selectedSection = section;
                });
              },
            ),
          ),
        ),

        // --------------------------------------------------
        // Selected Statistics section
        // --------------------------------------------------
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
            child: switch (_selectedSection) {
              _StatisticsSection.overview => const _OverviewContent(),
              _StatisticsSection.geography => const _GeographyContent(),
              _StatisticsSection.aviation => const _AviationContent(),
              _StatisticsSection.trips => const _TripsContent(),
            },
          ),
        ),
      ],
    );
  }
}

class _OverviewContent extends StatelessWidget {
  const _OverviewContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsOverviewCubit, StatisticsOverviewState>(
      builder: (context, state) {
        if (state.isLoading && state.overview == null) {
          return const AppLoadingState(
            message: 'Loading your travel statistics...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message: state.errorMessage ?? 'Unable to load your statistics.',
            onRetry: context.read<StatisticsOverviewCubit>().refresh,
          );
        }

        final overview = state.overview;

        if (overview == null) {
          return const AppLoadingState();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WorldExplorationCard(exploration: overview.exploration),

            const SizedBox(height: 32),

            Text(
              'YOUR TRAVEL IN NUMBERS',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),

            const SizedBox(height: 16),

            StatisticsSummaryGrid(summary: overview.summary),

            const SizedBox(height: 36),

            Text(
              'TRAVEL OVER TIME',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),

            const SizedBox(height: 18),

            const StatisticsTimelineSection(),
            const SizedBox(height: 36),

            Text(
              'TRAVEL HIGHLIGHTS',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),

            const SizedBox(height: 18),

            const StatisticsHighlightsSection(),
          ],
        );
      },
    );
  }
}

class _GeographyContent extends StatelessWidget {
  const _GeographyContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsOverviewCubit, StatisticsOverviewState>(
      builder: (context, state) {
        if (state.isLoading && state.overview == null) {
          return const AppLoadingState(
            message: 'Loading geographic statistics...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ?? 'Unable to load geographic statistics.',
            onRetry: context.read<StatisticsOverviewCubit>().refresh,
          );
        }

        final overview = state.overview;

        if (overview == null) {
          return const AppLoadingState();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GeographyStatisticsSection(overview: overview),

            const SizedBox(height: 36),

            const GeographyRankingsSection(),

            const SizedBox(height: 36),

            const GeographyMilestonesSection(),

            const SizedBox(height: 36),

            const GeographyPersonalDetailsSection(),
          ],
        );
      },
    );
  }
}

class _AviationContent extends StatelessWidget {
  const _AviationContent();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<StatisticsOverviewCubit, StatisticsOverviewState>(
      builder: (context, state) {
        if (state.isLoading && state.overview == null) {
          return const AppLoadingState(
            message: 'Loading aviation statistics...',
          );
        }

        if (state.hasError) {
          return AppErrorState(
            message:
                state.errorMessage ?? 'Unable to load aviation statistics.',
            onRetry: context.read<StatisticsOverviewCubit>().refresh,
          );
        }

        final overview = state.overview;

        if (overview == null) {
          return const AppLoadingState();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,

          children: [
            AviationOverviewSection(summary: overview.summary),

            const SizedBox(height: 36),

            const AviationRankingsSection(),

            const SizedBox(height: 36),

            const AviationFlightRecordsSection(),

            const SizedBox(height: 36),

            const AviationFlightActivitySection(),
          ],
        );
      },
    );
  }
}

class _StatisticsStickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _StatisticsStickyHeaderDelegate({
    required this.child,
    required this.backgroundColor,
  });

  final Widget child;
  final Color backgroundColor;

  @override
  double get minExtent => 76;

  @override
  double get maxExtent => 76;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return ColoredBox(
      color: backgroundColor,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: child,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StatisticsStickyHeaderDelegate oldDelegate) {
    return oldDelegate.child != child ||
        oldDelegate.backgroundColor != backgroundColor;
  }
}

class _TripsContent extends StatelessWidget {
  const _TripsContent();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TripStatisticsOverviewSection(),

        SizedBox(height: 36),

        TripRecordsSection(),

        SizedBox(height: 36),

        TripActivitySection(),

        SizedBox(height: 36),

        TripInsightsSection(),
      ],
    );
  }
}
