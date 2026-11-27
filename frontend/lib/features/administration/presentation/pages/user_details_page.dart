import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/admin_user_actions_cubit.dart';
import '../../application/admin_user_actions_state.dart';
import '../../domain/admin_user.dart';
import '../../domain/admin_user_action_failure.dart';
import '../../domain/administration_failure.dart';

/// Displays the administrative details of one user account.
///
/// The account representation comes from AdminUserActionsCubit.
///
/// Administrative mutations are introduced separately, together with
/// confirmation dialogs and explicit user interaction.
class UserDetailsPage extends StatelessWidget {
  const UserDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('User Details')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: BlocBuilder<AdminUserActionsCubit, AdminUserActionsState>(
              builder: (context, state) {
                if (state.isAccessDenied) {
                  return _AccessDeniedState(phase: state.phase);
                }

                final user = state.user;

                if (user == null) {
                  return const _UnavailableState();
                }

                return ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  children: [
                    _UserIdentity(user: user),

                    const SizedBox(height: 32),

                    const _SectionHeading(title: 'ACCOUNT INFORMATION'),

                    const SizedBox(height: 12),

                    _AccountInformation(user: user),

                    const SizedBox(height: 32),

                    const _SectionHeading(title: 'ACCOUNT STATUS'),

                    const SizedBox(height: 12),

                    _AccountStatus(user: user),

                    if (state.isSubmitting) ...[
                      const SizedBox(height: 24),

                      const _OperationProgress(),
                    ],

                    if (state.phase == AdminUserActionsPhase.success) ...[
                      const SizedBox(height: 24),

                      _OperationFeedback(state: state),
                    ],

                    if (state.phase == AdminUserActionsPhase.failure) ...[
                      const SizedBox(height: 24),

                      _OperationFeedback(state: state),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Identity
// -----------------------------------------------------------------------------

class _UserIdentity extends StatelessWidget {
  const _UserIdentity({required this.user});

  final AdminUser user;

  String get _initials {
    final words = user.preferredName
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();

    if (words.isEmpty) return '?';

    if (words.length == 1) {
      final word = words.first;

      return word.substring(0, word.length >= 2 ? 2 : 1).toUpperCase();
    }

    return '${words.first[0]}${words.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        CircleAvatar(
          radius: 36,
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: Text(
            _initials,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onPrimaryContainer,
            ),
          ),
        ),

        const SizedBox(height: 16),

        Text(
          user.preferredName,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 4),

        Text(
          '@${user.username}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 16),

        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatusChip(
              label: user.isActive ? 'Active' : 'Inactive',
              icon: user.isActive
                  ? Icons.check_circle_outline
                  : Icons.remove_circle_outline,
              emphasized: user.isActive,
            ),

            _StatusChip(
              label: user.isAdmin ? 'Administrator' : 'Regular User',
              icon: user.isAdmin
                  ? Icons.admin_panel_settings_outlined
                  : Icons.person_outline,
              emphasized: user.isAdmin,
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.icon,
    required this.emphasized,
  });

  final String label;
  final IconData icon;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Chip(
      avatar: Icon(
        icon,
        size: 18,
        color: emphasized
            ? colorScheme.onPrimaryContainer
            : colorScheme.onSurfaceVariant,
      ),
      label: Text(label),
      backgroundColor: emphasized
          ? colorScheme.primaryContainer
          : colorScheme.surfaceContainerHighest,
      side: BorderSide.none,
    );
  }
}

// -----------------------------------------------------------------------------
// Sections
// -----------------------------------------------------------------------------

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Text(
      title,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.primary,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.1,
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Account information
// -----------------------------------------------------------------------------

class _AccountInformation extends StatelessWidget {
  const _AccountInformation({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _InformationRow(label: 'Username', value: user.username),

          const Divider(height: 1),

          _InformationRow(label: 'Email', value: user.email ?? 'Not provided'),

          const Divider(height: 1),

          _InformationRow(
            label: 'Display Name',
            value: user.displayName?.trim().isNotEmpty == true
                ? user.displayName!
                : 'Not provided',
          ),

          const Divider(height: 1),

          _InformationRow(label: 'Created', value: _formatDate(user.createdAt)),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    // Use UTC for stable administrative timestamps.
    final utc = date.toUtc();

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    final month = months[utc.month - 1];

    return '${utc.day} $month ${utc.year}';
  }
}

class _InformationRow extends StatelessWidget {
  const _InformationRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Row(
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              softWrap: true,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Account status
// -----------------------------------------------------------------------------

class _AccountStatus extends StatelessWidget {
  const _AccountStatus({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _InformationRow(
            label: 'Active Account',
            value: user.isActive ? 'Yes' : 'No',
          ),

          const Divider(height: 1),

          _InformationRow(
            label: 'Administrator',
            value: user.isAdmin ? 'Yes' : 'No',
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Operation feedback
// -----------------------------------------------------------------------------

class _OperationProgress extends StatelessWidget {
  const _OperationProgress();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Row(
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),

            SizedBox(width: 14),

            Expanded(child: Text('Updating account...')),
          ],
        ),
      ),
    );
  }
}

class _OperationFeedback extends StatelessWidget {
  const _OperationFeedback({required this.state});

  final AdminUserActionsState state;

  String get _message {
    if (state.phase == AdminUserActionsPhase.success) {
      switch (state.action) {
        case AdminUserAction.changeActiveStatus:
          return 'Account status updated successfully.';

        case AdminUserAction.changeAdminStatus:
          return 'Administrator privileges updated successfully.';

        case AdminUserAction.resetPassword:
          return 'Password reset successfully.';

        case AdminUserAction.revokeSessions:
          final count = state.revokedCount ?? 0;

          if (count == 0) {
            return 'No sessions needed revocation.';
          }

          if (count == 1) {
            return '1 session revoked.';
          }

          return '$count sessions revoked.';

        case null:
          return 'Account updated successfully.';
      }
    }

    switch (state.actionFailure) {
      case AdminUserActionFailure.notFound:
        return 'This account no longer exists. Return to User Management '
            'and refresh the list.';

      case AdminUserActionFailure.conflict:
        return 'This operation conflicts with the current account rules.';

      case AdminUserActionFailure.validation:
        return 'The information was rejected by the server.';

      case null:
        break;
    }

    switch (state.administrationFailure) {
      case AdministrationFailure.unavailable:
        return 'Unable to connect to the server. '
            'Verify the account status before trying again.';

      case AdministrationFailure.unexpected:
      case AdministrationFailure.unauthorized:
      case AdministrationFailure.forbidden:
      case null:
        return 'Unable to complete the administrative operation.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final success = state.phase == AdminUserActionsPhase.success;
    final theme = Theme.of(context);

    final backgroundColor = success
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.errorContainer;

    final foregroundColor = success
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onErrorContainer;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            success ? Icons.check_circle_outline : Icons.error_outline,
            color: foregroundColor,
          ),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              _message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Access denied / unavailable
// -----------------------------------------------------------------------------

class _AccessDeniedState extends StatelessWidget {
  const _AccessDeniedState({required this.phase});

  final AdminUserActionsPhase phase;

  @override
  Widget build(BuildContext context) {
    final message = phase == AdminUserActionsPhase.unauthorized
        ? 'Your session is no longer authorized to access user administration.'
        : 'You no longer have permission to manage user accounts.';

    return _CenteredMessage(
      icon: Icons.admin_panel_settings_outlined,
      message: message,
    );
  }
}

class _UnavailableState extends StatelessWidget {
  const _UnavailableState();

  @override
  Widget build(BuildContext context) {
    return const _CenteredMessage(
      icon: Icons.person_off_outlined,
      message: 'User information is unavailable.',
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: theme.colorScheme.onSurfaceVariant),

            const SizedBox(height: 16),

            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}
