import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/presentation/widgets/adaptive_settings_dropdown.dart';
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
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Country System',
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    AdaptiveSettingsDropdown<CountryCountingSystem>(
                      value: preferences.countryCountingSystem,
                      semanticLabel: 'Country counting standard',
                      options: const [
                        AdaptiveSettingsOption(
                          value: CountryCountingSystem.un195,
                          label: 'UN (195)',
                        ),
                        AdaptiveSettingsOption(
                          value: CountryCountingSystem.un197,
                          label: 'UN + Kosovo + Taiwan',
                        ),
                        AdaptiveSettingsOption(
                          value: CountryCountingSystem.allTerritories,
                          label: 'UN + All Territories',
                        ),
                      ],
                      onChanged: canEdit
                          ? (value) {
                              unawaited(
                                context
                                    .read<PreferencesCubit>()
                                    .updateCountryCountingSystem(value),
                              );
                            }
                          : null,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'Choose which countries and territories '
                'are included in your country count.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),

            if (state.isSaving) ...[
              const SizedBox(height: 12),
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
