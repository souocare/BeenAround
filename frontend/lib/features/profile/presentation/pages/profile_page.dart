import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/domain/authenticated_user.dart';
import '../../../../app/theme/theme_cubit.dart';
import '../widgets/theme_option.dart';

class ProfilePage extends StatelessWidget {
  const ProfilePage({required this.user, required this.onLogout});

  final AuthenticatedUser user;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CircleAvatar(
                radius: 36,
                backgroundColor: colors.surfaceContainerHigh,
                child: Icon(Icons.person, size: 36, color: colors.primary),
              ),

              const SizedBox(height: 20),

              Text(
                user.displayName,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),

              const SizedBox(height: 8),

              Text(
                '@${user.username}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 36),

              Text(
                'Appearance',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Choose how BeenAround looks on this device.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 16),

              BlocBuilder<ThemeCubit, ThemeMode>(
                builder: (context, selectedMode) {
                  return Column(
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
                  );
                },
              ),

              const SizedBox(height: 32),

              FilledButton.icon(
                onPressed: onLogout,
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
