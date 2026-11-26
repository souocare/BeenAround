import 'dart:async';

import 'package:beenaround/core/presentation/widgets/adaptive_settings_dropdown.dart';
import 'package:beenaround/features/preferences/presentation/navigation/open_country_count.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../preferences/application/preferences_cubit.dart';
import '../../../preferences/application/preferences_state.dart';
import '../../../preferences/domain/user_preferences.dart';
import '../../../preferences/presentation/appearance_theme_mapper.dart';

import 'profile_settings_group.dart';
import 'profile_settings_tile.dart';
import 'theme_option.dart';

class ProfilePreferencesSection extends StatelessWidget {
  const ProfilePreferencesSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PreferencesCubit, PreferencesState>(
      builder: (context, state) {
        final preferences = state.preferences;

        if (preferences == null) {
          return _PreferencesAvailability(state: state);
        }

        return _LoadedPreferences(state: state, preferences: preferences);
      },
    );
  }
}

class _PreferencesAvailability extends StatelessWidget {
  const _PreferencesAvailability({required this.state});

  final PreferencesState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final failed = state.phase == PreferencesPhase.failure;

    return ProfileSettingsGroup(
      title: 'Preferences',
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: failed
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Unable to load preferences.',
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
                          context.read<PreferencesCubit>().loadPreferences(),
                        );
                      },
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                    ),
                  ],
                )
              : const Row(
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),

                    SizedBox(width: 16),

                    Text('Loading preferences...'),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LoadedPreferences extends StatelessWidget {
  const _LoadedPreferences({required this.state, required this.preferences});

  final PreferencesState state;
  final UserPreferences preferences;

  @override
  Widget build(BuildContext context) {
    final preferencesCubit = context.read<PreferencesCubit>();

    final canEdit = state.phase == PreferencesPhase.ready && !state.isSaving;

    final selectedTheme = preferences.appearance.toThemeMode();
    final savingIndicator = state.isSaving
        ? const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(minHeight: 2),
          )
        : const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProfileSettingsGroup(
          title: 'Preferences',
          children: [
            const ProfileSettingsTile(
              icon: Icons.language_outlined,
              title: 'Language',
              subtitle: 'English',
            ),

            _DistanceUnitSetting(
              selectedUnit: preferences.distanceUnit,
              enabled: canEdit,
              onChanged: (unit) {
                unawaited(preferencesCubit.updateDistanceUnit(unit));
              },
            ),

            ProfileSettingsTile(
              icon: Icons.public_outlined,
              title: 'Country Count',
              subtitle: 'Country counting and continents.',
              onTap: () => openCountryCount(context),
            ),

            const ProfileSettingsTile(
              icon: Icons.map_outlined,
              title: 'Map Preferences',
              subtitle: 'Customize your travel map.',
            ),
          ],
        ),

        const SizedBox(height: 28),

        ProfileSettingsGroup(
          title: 'Appearance',
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ThemeOption(
                    title: 'Dark',
                    subtitle: 'Use the dark appearance.',
                    icon: Icons.dark_mode_outlined,
                    mode: ThemeMode.dark,
                    selectedMode: selectedTheme,
                    onTap: canEdit
                        ? () {
                            unawaited(
                              preferencesCubit.updateAppearance(
                                AppearancePreference.dark,
                              ),
                            );
                          }
                        : null,
                  ),

                  ThemeOption(
                    title: 'Light',
                    subtitle: 'Use the light appearance.',
                    icon: Icons.light_mode_outlined,
                    mode: ThemeMode.light,
                    selectedMode: selectedTheme,
                    onTap: canEdit
                        ? () {
                            unawaited(
                              preferencesCubit.updateAppearance(
                                AppearancePreference.light,
                              ),
                            );
                          }
                        : null,
                  ),

                  ThemeOption(
                    title: 'System',
                    subtitle: 'Follow your device settings.',
                    icon: Icons.brightness_auto_outlined,
                    mode: ThemeMode.system,
                    selectedMode: selectedTheme,
                    onTap: canEdit
                        ? () {
                            unawaited(
                              preferencesCubit.updateAppearance(
                                AppearancePreference.system,
                              ),
                            );
                          }
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),

        if (state.isSaving) ...[
          const SizedBox(height: 12),

          const LinearProgressIndicator(),
        ],

        if (state.actionFailure != null) ...[
          const SizedBox(height: 12),

          _PreferencesSaveError(),
        ],
      ],
    );
  }
}

class _DistanceUnitSetting extends StatelessWidget {
  const _DistanceUnitSetting({
    required this.selectedUnit,
    required this.enabled,
    required this.onChanged,
  });

  final DistanceUnit selectedUnit;
  final bool enabled;
  final ValueChanged<DistanceUnit> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(
            Icons.straighten_outlined,
            size: 22,
            color: colors.onSurfaceVariant,
          ),

          const SizedBox(width: 16),

          Expanded(
            child: Text(
              'Distance Unit',
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),

          const SizedBox(width: 8),

          AdaptiveSettingsDropdown<DistanceUnit>(
            key: const ValueKey('distance-unit-dropdown'),
            value: selectedUnit,
            semanticLabel: 'Distance unit',
            options: const [
              AdaptiveSettingsOption<DistanceUnit>(
                value: DistanceUnit.km,
                label: 'Kilometers',
              ),
              AdaptiveSettingsOption<DistanceUnit>(
                value: DistanceUnit.mi,
                label: 'Miles',
              ),
            ],
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _PreferencesSaveError extends StatelessWidget {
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
              'Unable to save your preferences. Please try again.',
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
