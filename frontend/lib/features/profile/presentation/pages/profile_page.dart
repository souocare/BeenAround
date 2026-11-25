import 'package:beenaround/features/sessions/presentation/navigation/open_active_sessions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/authenticated_user.dart';
import '../../../../app/theme/theme_cubit.dart';

import '../widgets/profile_header.dart';
import '../widgets/profile_settings_group.dart';
import '../widgets/profile_settings_tile.dart';
import '../widgets/theme_option.dart';
import '../../../statistics/domain/statistics_repository.dart';
import '../../application/profile_statistics_cubit.dart';
import '../widgets/profile_statistics.dart';
import '../../../account/presentation/navigation/open_personal_information.dart';
import '../../../account/presentation/navigation/open_change_password.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.user, required this.onLogout, super.key});

  final AuthenticatedUser user;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return BlocProvider(
      create: (context) => ProfileStatisticsCubit(
        repository: context.read<StatisticsRepository>(),
      )..load(),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Identity
                ProfileHeader(user: user),

                const SizedBox(height: 24),

                const ProfileStatistics(),

                const SizedBox(height: 36),

                // Account
                ProfileSettingsGroup(
                  title: 'Account',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.person_outline,
                      title: 'Personal Information',
                      subtitle: 'Manage your account details.',
                      onTap: () => openPersonalInformation(context),
                    ),
                    const ProfileSettingsTile(
                      icon: Icons.shield_outlined,
                      title: 'Privacy & Data',
                      subtitle: 'Manage your personal information.',
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                ProfileSettingsGroup(
                  title: 'Security',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.lock_outline,
                      title: 'Change Password',
                      subtitle: 'Update your account password.',
                      onTap: () => openChangePassword(context),
                    ),
                    ProfileSettingsTile(
                      icon: Icons.devices_outlined,
                      title: 'Active Sessions',
                      subtitle: 'Manage where you\'re signed in.',
                      onTap: () => openActiveSessions(context),
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Preferences
                const ProfileSettingsGroup(
                  title: 'Preferences',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.language_outlined,
                      title: 'Language',
                      subtitle: 'English',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.straighten_outlined,
                      title: 'Units & Metrics',
                      subtitle: 'Distance and measurement units.',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.public_outlined,
                      title: 'Country Count',
                      subtitle: 'Country counting and continents.',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.map_outlined,
                      title: 'Map Preferences',
                      subtitle: 'Customize your travel map.',
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Appearance
                ProfileSettingsGroup(
                  title: 'Appearance',
                  children: [
                    BlocBuilder<ThemeCubit, ThemeMode>(
                      builder: (context, selectedMode) {
                        return Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              ThemeOption(
                                title: 'Dark',
                                subtitle: 'Use the dark appearance.',
                                icon: Icons.dark_mode_outlined,
                                mode: ThemeMode.dark,
                                selectedMode: selectedMode,
                              ),
                              ThemeOption(
                                title: 'Light',
                                subtitle: 'Use the light appearance.',
                                icon: Icons.light_mode_outlined,
                                mode: ThemeMode.light,
                                selectedMode: selectedMode,
                              ),
                              ThemeOption(
                                title: 'System',
                                subtitle: 'Follow your device settings.',
                                icon: Icons.brightness_auto_outlined,
                                mode: ThemeMode.system,
                                selectedMode: selectedMode,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),

                const SizedBox(height: 28),

                // Data Management
                const ProfileSettingsGroup(
                  title: 'Data',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.download_outlined,
                      title: 'Export My Data',
                      subtitle: 'Download your personal travel history.',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.delete_outline,
                      title: 'Delete Account',
                      subtitle: 'Permanently remove your account and data.',
                      isDestructive: true,
                    ),
                  ],
                ),

                // Administration
                if (user.isAdmin) ...[
                  const SizedBox(height: 28),
                  const ProfileSettingsGroup(
                    title: 'Administration',
                    children: [
                      ProfileSettingsTile(
                        icon: Icons.people_outline,
                        title: 'User Management',
                        subtitle: 'Manage accounts and permissions.',
                      ),
                      ProfileSettingsTile(
                        icon: Icons.dns_outlined,
                        title: 'Server Overview',
                        subtitle: 'Server health and information.',
                      ),
                      ProfileSettingsTile(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'Instance Settings',
                        subtitle: 'Configure this BeenAround instance.',
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 28),

                // About
                const ProfileSettingsGroup(
                  title: 'About',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.info_outline,
                      title: 'About BeenAround',
                      subtitle: 'Application information and version.',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Privacy Policy',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.description_outlined,
                      title: 'Terms of Use',
                    ),
                    ProfileSettingsTile(
                      icon: Icons.attribution_outlined,
                      title: 'Licenses & Attributions',
                    ),
                  ],
                ),

                const SizedBox(height: 36),

                // Logout
                OutlinedButton.icon(
                  onPressed: onLogout,
                  icon: const Icon(Icons.logout),
                  label: const Text('Sign Out'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.error,
                    side: BorderSide(
                      color: colors.error.withValues(alpha: 0.4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 20,
                    ),
                  ),
                ),

                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
