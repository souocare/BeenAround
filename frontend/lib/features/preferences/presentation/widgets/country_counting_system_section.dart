import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/preferences_cubit.dart';
import '../../application/preferences_state.dart';
import '../../domain/user_preferences.dart';

class CountryCountingSystemSection extends StatelessWidget {
  const CountryCountingSystemSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferencesCubit, PreferencesState>(
      builder: (context, state) {
        final preferences = state.preferences;

        if (preferences == null) {
          return _UnavailablePreferences(state: state);
        }

        final canEdit =
            state.phase == PreferencesPhase.ready && !state.isSaving;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _CountingOption(
                    title: 'UN (195)',
                    subtitle: 'UN members and observer states.',
                    value: CountryCountingSystem.un195,
                    selected: preferences.countryCountingSystem,
                    enabled: canEdit,
                  ),

                  const Divider(height: 1),

                  _CountingOption(
                    title: 'UN + Kosovo + Taiwan (197)',
                    subtitle: 'Includes Kosovo and Taiwan.',
                    value: CountryCountingSystem.un197,
                    selected: preferences.countryCountingSystem,
                    enabled: canEdit,
                  ),

                  const Divider(height: 1),

                  _CountingOption(
                    title: 'UN + All Territories',
                    subtitle:
                        'Includes all available countries and territories.',
                    value: CountryCountingSystem.allTerritories,
                    selected: preferences.countryCountingSystem,
                    enabled: canEdit,
                  ),
                ],
              ),
            ),

            if (state.isSaving) ...[
              const SizedBox(height: 8),

              const LinearProgressIndicator(minHeight: 2),
            ],

            if (state.actionFailure != null) ...[
              const SizedBox(height: 12),

              const _CountingSaveError(),
            ],
          ],
        );
      },
    );
  }
}

class _CountingOption extends StatelessWidget {
  const _CountingOption({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.selected,
    required this.enabled,
  });

  final String title;
  final String subtitle;

  final CountryCountingSystem value;
  final CountryCountingSystem selected;

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final isSelected = value == selected;

    return InkWell(
      onTap: enabled
          ? () {
              unawaited(
                context.read<PreferencesCubit>().updateCountryCountingSystem(
                  value,
                ),
              );
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: isSelected ? colors.primary : colors.onSurface,
                    ),
                  ),

                  const SizedBox(height: 5),

                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 12),

            Icon(
              isSelected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: isSelected ? colors.primary : colors.onSurfaceVariant,
              size: 23,
            ),
          ],
        ),
      ),
    );
  }
}

class _UnavailablePreferences extends StatelessWidget {
  const _UnavailablePreferences({required this.state});

  final PreferencesState state;

  @override
  Widget build(BuildContext context) {
    final failed = state.phase == PreferencesPhase.failure;

    if (!failed) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Unable to load country counting preferences.'),

        const SizedBox(height: 12),

        TextButton.icon(
          onPressed: () {
            unawaited(context.read<PreferencesCubit>().loadPreferences());
          },
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      ],
    );
  }
}

class _CountingSaveError extends StatelessWidget {
  const _CountingSaveError();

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
              'Unable to save your country counting preference. '
              'Please try again.',
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
