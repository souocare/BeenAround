import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/continent_assignments_cubit.dart';
import '../../application/continent_assignments_state.dart';
import '../../domain/continent_assignment.dart';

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
                if (index > 0) const Divider(height: 1),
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
    final colors = theme.colorScheme;
    final cubit = context.read<ContinentAssignmentsCubit>();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  assignment.countryName,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),

              const SizedBox(width: 12),

              if (isSaving)
                const Padding(
                  padding: EdgeInsets.only(right: 12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),

              DropdownButton<String>(
                key: ValueKey('continent-${assignment.countryCode}'),
                value: assignment.effectiveContinent,
                underline: const SizedBox.shrink(),
                isDense: true,
                items: [
                  for (final continent in assignment.allowedContinents)
                    DropdownMenuItem<String>(
                      value: continent,
                      child: Text(continent),
                    ),
                ],
                onChanged: enabled
                    ? (continent) {
                        if (continent == null ||
                            continent == assignment.effectiveContinent) {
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

          if (assignment.isOverridden) ...[
            const SizedBox(height: 6),

            Row(
              children: [
                Icon(Icons.tune_outlined, size: 14, color: colors.primary),

                const SizedBox(width: 6),

                Text(
                  'Customized',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                  ),
                ),

                const Spacer(),

                TextButton(
                  key: ValueKey('reset-${assignment.countryCode}'),
                  onPressed: enabled
                      ? () {
                          unawaited(
                            cubit.resetAssignment(
                              countryCode: assignment.countryCode,
                            ),
                          );
                        }
                      : null,
                  child: const Text('Reset'),
                ),
              ],
            ),
          ],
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
