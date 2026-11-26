import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/continent_assignments_cubit.dart';
import '../../application/continent_assignments_state.dart';
import '../../domain/continent_assignment.dart';
import '../../../../app/widgets/country_flag.dart';
import '../../../../core/presentation/widgets/adaptive_settings_dropdown.dart';

class ContinentAssignmentsSection extends StatelessWidget {
  const ContinentAssignmentsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ContinentAssignmentsCubit, ContinentAssignmentsState>(
      builder: (context, state) {
        switch (state.phase) {
          case ContinentAssignmentsPhase.initial:
          case ContinentAssignmentsPhase.loading:
            return const _LoadingAssignments();

          case ContinentAssignmentsPhase.failure:
            return const _AssignmentsLoadError();

          case ContinentAssignmentsPhase.ready:
            return _LoadedAssignments(state: state);
        }
      },
    );
  }
}

class _LoadingAssignments extends StatelessWidget {
  const _LoadingAssignments();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 16),
            Expanded(child: Text('Loading continent assignments...')),
          ],
        ),
      ),
    );
  }
}

class _AssignmentsLoadError extends StatelessWidget {
  const _AssignmentsLoadError();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Unable to load continent assignments.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                unawaited(
                  context.read<ContinentAssignmentsCubit>().loadAssignments(),
                );
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadedAssignments extends StatelessWidget {
  const _LoadedAssignments({required this.state});

  final ContinentAssignmentsState state;

  @override
  Widget build(BuildContext context) {
    if (state.assignments.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text('No configurable continent assignments available.'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (
                var index = 0;
                index < state.assignments.length;
                index++
              ) ...[
                if (index > 0)
                  const Divider(height: 1, indent: 52, endIndent: 16),
                _AssignmentRow(
                  assignment: state.assignments[index],
                  enabled: !state.isSaving,
                  isSaving:
                      state.isSaving &&
                      state.savingCountryCode ==
                          state.assignments[index].countryCode,
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 8),

        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Choose how countries with different geographic '
            'classifications are assigned to continents.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),

        if (state.actionFailure != null) ...[
          const SizedBox(height: 12),
          const _AssignmentSaveError(),
        ],
      ],
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    required this.assignment,
    required this.enabled,
    required this.isSaving,
  });

  final ContinentAssignment assignment;
  final bool enabled;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cubit = context.read<ContinentAssignmentsCubit>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          CountryFlag(
            countryCode: assignment.countryCode,
            size: 24,
            showBackground: false,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              assignment.countryName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          const SizedBox(width: 8),

          if (isSaving) ...[
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),

            const SizedBox(width: 8),
          ],

          AdaptiveSettingsDropdown<String>(
            key: ValueKey('continent-${assignment.countryCode}'),
            value: assignment.effectiveContinent,
            semanticLabel: '${assignment.countryName} continent',
            options: [
              for (final continent in assignment.allowedContinents)
                AdaptiveSettingsOption<String>(
                  value: continent,
                  label: continent,
                ),
            ],
            onChanged: enabled
                ? (continent) {
                    if (continent == assignment.effectiveContinent) {
                      return;
                    }

                    unawaited(
                      cubit.setAssignment(
                        countryCode: assignment.countryCode,
                        continent: continent,
                      ),
                    );
                  }
                : null,
          ),
        ],
      ),
    );
  }
}

class _AssignmentSaveError extends StatelessWidget {
  const _AssignmentSaveError();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colors.onErrorContainer),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              'Unable to save the continent assignment. '
              'Please try again.',
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
