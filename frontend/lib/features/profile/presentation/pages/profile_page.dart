import 'package:beenaround/features/account/presentation/navigation/open_delete_account.dart';
import 'package:beenaround/features/account/presentation/navigation/open_personal_export.dart';
import 'package:beenaround/features/account/presentation/navigation/open_personal_import.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_instance_settings.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_server_overview.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_user_management.dart';
import 'package:beenaround/features/auth/data/public_instance_repository.dart';
import 'package:beenaround/features/profile/presentation/pages/about_beenaround_page.dart';
import 'package:beenaround/features/sessions/presentation/navigation/open_active_sessions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/authenticated_user.dart';

import '../widgets/profile_header.dart';
import '../widgets/profile_settings_group.dart';
import '../widgets/profile_settings_tile.dart';
import '../widgets/profile_preferences_section.dart';
import '../../../statistics/domain/statistics_repository.dart';
import '../../application/profile_statistics_cubit.dart';
import '../widgets/profile_statistics.dart';
import '../../../account/presentation/navigation/open_personal_information.dart';
import '../../../account/presentation/navigation/open_change_password.dart';
import '../../../auth/application/auth_cubit.dart';
import '../../../explore/application/explore_cubit.dart';
import '../../../preferences/application/preferences_cubit.dart';
import '../../../legal/domain/legal_document.dart';
import '../../../legal/presentation/navigation/open_legal_document.dart';
import '../../../legal/presentation/pages/licenses_and_attributions_page.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.user, required this.onLogout, super.key});

  final AuthenticatedUser user;
  final Future<void> Function() onLogout;

  Future<void> _openPersonalImport(BuildContext context) async {
    final authCubit = context.read<AuthCubit>();
    final sessionGeneration = authCubit.sessionGeneration;
    final userId = authCubit.state.user?.id;

    final exploreCubit = context.read<ExploreCubit>();
    final preferencesCubit = context.read<PreferencesCubit>();
    final statisticsCubit = context.read<ProfileStatisticsCubit>();

    final mayHaveChanged = await openPersonalImport(context);

    if (!mayHaveChanged ||
        !context.mounted ||
        authCubit.isClosed ||
        authCubit.sessionGeneration != sessionGeneration ||
        !authCubit.state.isAuthenticated ||
        authCubit.state.user?.id != userId) {
      return;
    }

    await Future.wait<void>([
      if (!exploreCubit.isClosed) exploreCubit.refresh(),

      if (!preferencesCubit.isClosed)
        preferencesCubit.loadPreferences(force: true),

      if (!statisticsCubit.isClosed) statisticsCubit.load(),
    ]);
  }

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
                // Preferences and Appearance
                const ProfilePreferencesSection(),

                const SizedBox(height: 28),

                // Data Management
                // Data Management
                ProfileSettingsGroup(
                  title: 'Data',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.download_outlined,
                      title: 'Export My Data',
                      subtitle: 'Download your personal travel history.',
                      onTap: () => openPersonalExport(context),
                    ),

                    Builder(
                      builder: (context) {
                        return ProfileSettingsTile(
                          icon: Icons.upload_file_outlined,
                          title: 'Import My Data',
                          subtitle: 'Restore or merge your travel history.',
                          onTap: () => _openPersonalImport(context),
                        );
                      },
                    ),

                    ProfileSettingsTile(
                      icon: Icons.delete_outline,
                      title: 'Delete Account',
                      subtitle: 'Permanently remove your account and data.',
                      isDestructive: true,
                      onTap: () => openDeleteAccount(context),
                    ),
                  ],
                ),

                // Administration
                if (user.isAdmin) ...[
                  const SizedBox(height: 28),

                  ProfileSettingsGroup(
                    title: 'Administration',
                    children: [
                      ProfileSettingsTile(
                        icon: Icons.people_outline,
                        title: 'User Management',
                        subtitle: 'Manage accounts and permissions.',
                        onTap: () => openUserManagement(context),
                      ),

                      ProfileSettingsTile(
                        icon: Icons.dns_outlined,
                        title: 'Server Overview',
                        subtitle: 'View information about this instance.',
                        onTap: () => openServerOverview(context),
                      ),

                      ProfileSettingsTile(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'Instance Settings',
                        subtitle: 'Configure this BeenAround instance.',
                        onTap: () => openInstanceSettings(context),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 28),

                // About
                // About
                ProfileSettingsGroup(
                  title: 'About',
                  children: [
                    ProfileSettingsTile(
                      icon: Icons.info_outline,
                      title: 'About BeenAround',
                      subtitle: 'Application information and version.',
                      onTap: () {
                        final repository = context
                            .read<PublicInstanceRepository>();

                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => AboutBeenAroundPage(
                              publicInstanceRepository: repository,
                            ),
                          ),
                        );
                      },
                    ),
                    ProfileSettingsTile(
                      icon: Icons.privacy_tip_outlined,
                      title: 'Privacy Policy',
                      onTap: () => openLegalDocument(
                        context,
                        LegalDocument.privacyPolicy,
                      ),
                    ),
                    ProfileSettingsTile(
                      icon: Icons.description_outlined,
                      title: 'Terms of Use',
                      onTap: () =>
                          openLegalDocument(context, LegalDocument.termsOfUse),
                    ),
                    ProfileSettingsTile(
                      icon: Icons.attribution_outlined,
                      title: 'Licenses & Attributions',
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => const LicensesAndAttributionsPage(),
                        ),
                      ),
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
