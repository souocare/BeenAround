import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/profile_statistics_cubit.dart';
import '../../application/profile_statistics_state.dart';

class ProfileStatistics extends StatelessWidget {
  const ProfileStatistics({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ProfileStatisticsCubit, ProfileStatisticsState>(
      builder: (context, state) {
        return switch (state.status) {
          ProfileStatisticsStatus.initial ||
          ProfileStatisticsStatus.loading => const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),

          ProfileStatisticsStatus.success => _StatisticsContent(
            countries: state.countries,
            cities: state.cities,
            trips: state.trips,
          ),

          ProfileStatisticsStatus.failure => _StatisticsError(
            onRetry: () {
              context.read<ProfileStatisticsCubit>().load();
            },
          ),
        };
      },
    );
  }
}

class _StatisticsContent extends StatelessWidget {
  const _StatisticsContent({
    required this.countries,
    required this.cities,
    required this.trips,
  });

  final int countries;
  final int cities;
  final int trips;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        _StatisticItem(value: countries, label: 'Countries'),
        _Separator(color: colors.outlineVariant),
        _StatisticItem(value: cities, label: 'Cities'),
        _Separator(color: colors.outlineVariant),
        _StatisticItem(value: trips, label: 'Trips'),
      ],
    );
  }
}

class _StatisticItem extends StatelessWidget {
  const _StatisticItem({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$value',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: ' $label',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _Separator extends StatelessWidget {
  const _Separator({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class _StatisticsError extends StatelessWidget {
  const _StatisticsError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Unable to load travel statistics.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
