import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';

import '../../application/admin_user_actions_cubit.dart';
import '../../application/admin_user_actions_state.dart';
import '../../domain/admin_user.dart';

/// Security controls for an administratively selected user.
///
/// Sensitive actions require explicit confirmation and are bound
/// to the administrator session that initiated them.
class UserSecurityActions extends StatelessWidget {
  const UserSecurityActions({
    required this.user,
    required this.state,
    super.key,
  });

  final AdminUser user;
  final AdminUserActionsState state;

  @override
  Widget build(BuildContext context) {
    final authCubit = context.read<AuthCubit>();
    final authState = authCubit.state;
    final administrator = authState.user;

    final isSelf = administrator?.id == user.id;

    final canManage =
        authState.isAuthenticated &&
        administrator?.isAdmin == true &&
        !isSelf &&
        state.canSubmit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isSelf) ...[
          const _SecurityNotice(
            message:
                'Use your personal account settings to manage '
                'your own password and sessions.',
          ),
          const SizedBox(height: 12),
        ],
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Reset Password',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Set a new password for this account. '
                      'Existing sessions will be revoked.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('user-details-reset-password'),
                      onPressed: canManage
                          ? () => _resetPassword(context, authCubit)
                          : null,
                      icon: const Icon(Icons.password_outlined),
                      label: const Text('Reset Password'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Active Sessions',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Sign this user out of all devices.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      key: const Key('user-details-revoke-sessions'),
                      onPressed: canManage
                          ? () => _revokeSessions(context, authCubit)
                          : null,
                      icon: const Icon(Icons.logout_outlined),
                      label: const Text('Revoke All Sessions'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  bool _isValidAdministratorSession({
    required AuthCubit authCubit,
    required int sessionGeneration,
    required String administratorId,
  }) {
    final authState = authCubit.state;
    final administrator = authState.user;

    return authCubit.sessionGeneration == sessionGeneration &&
        authState.isAuthenticated &&
        administrator != null &&
        administrator.isAdmin &&
        administrator.id == administratorId &&
        administrator.id != user.id;
  }

  bool _canExecute({
    required BuildContext context,
    required AuthCubit authCubit,
    required int sessionGeneration,
    required String administratorId,
    required AdminUserActionsCubit actionsCubit,
  }) {
    if (!context.mounted || actionsCubit.isClosed) {
      return false;
    }

    if (!_isValidAdministratorSession(
      authCubit: authCubit,
      sessionGeneration: sessionGeneration,
      administratorId: administratorId,
    )) {
      return false;
    }

    return actionsCubit.state.canSubmit &&
        actionsCubit.state.user?.id == user.id;
  }

  Future<void> _resetPassword(BuildContext context, AuthCubit authCubit) async {
    final administrator = authCubit.state.user;

    if (administrator == null) return;

    final sessionGeneration = authCubit.sessionGeneration;
    final administratorId = administrator.id;
    final actionsCubit = context.read<AdminUserActionsCubit>();

    final newPassword = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PasswordResetDialog(username: user.username),
    );

    if (newPassword == null) return;

    if (!_canExecute(
      context: context,
      authCubit: authCubit,
      sessionGeneration: sessionGeneration,
      administratorId: administratorId,
      actionsCubit: actionsCubit,
    )) {
      return;
    }

    await actionsCubit.resetPassword(newPassword);
  }

  Future<void> _revokeSessions(
    BuildContext context,
    AuthCubit authCubit,
  ) async {
    final administrator = authCubit.state.user;

    if (administrator == null) return;

    final sessionGeneration = authCubit.sessionGeneration;
    final administratorId = administrator.id;
    final actionsCubit = context.read<AdminUserActionsCubit>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Revoke all sessions?'),
          content: Text(
            'This will sign ${user.username} out of all active '
            'sessions. They will need to sign in again.',
          ),
          actions: [
            TextButton(
              key: const Key('user-security-cancel'),
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('user-security-confirm'),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Revoke Sessions'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    if (!_canExecute(
      context: context,
      authCubit: authCubit,
      sessionGeneration: sessionGeneration,
      administratorId: administratorId,
      actionsCubit: actionsCubit,
    )) {
      return;
    }

    await actionsCubit.revokeSessions();
  }
}

// -----------------------------------------------------------------------------
// Password reset dialog
// -----------------------------------------------------------------------------

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({required this.username});

  final String username;

  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final _formKey = GlobalKey<FormState>();

  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _passwordVisible = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';

    if (password.length < 12) {
      return 'Password must contain at least 12 characters.';
    }

    if (password.length > 1024) {
      return 'Password must not exceed 1024 characters.';
    }

    return null;
  }

  String? _validateConfirmation(String? value) {
    if (value != _passwordController.text) {
      return 'Passwords do not match.';
    }

    return null;
  }

  void _confirm() {
    if (!_formKey.currentState!.validate()) return;

    // Passwords are never stored in Bloc state.
    //
    // The value is returned only to the caller that initiated
    // this confirmation.
    Navigator.of(context).pop(_passwordController.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset password?'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Set a new password for ${widget.username}. '
                  'All existing sessions will be revoked.',
                ),
                const SizedBox(height: 20),
                TextFormField(
                  key: const Key('user-security-new-password'),
                  controller: _passwordController,
                  obscureText: !_passwordVisible,
                  enableSuggestions: false,
                  autocorrect: false,
                  validator: _validatePassword,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    helperText: 'Minimum 12 characters',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      key: const Key('user-security-password-visibility'),
                      tooltip: _passwordVisible
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: () {
                        setState(() {
                          _passwordVisible = !_passwordVisible;
                        });
                      },
                      icon: Icon(
                        _passwordVisible
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                TextFormField(
                  key: const Key('user-security-confirm-password'),
                  controller: _confirmController,
                  obscureText: !_passwordVisible,
                  enableSuggestions: false,
                  autocorrect: false,
                  validator: _validateConfirmation,
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('user-security-password-cancel'),
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('user-security-password-confirm'),
          onPressed: _confirm,
          child: const Text('Reset Password'),
        ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Security notice
// -----------------------------------------------------------------------------

class _SecurityNotice extends StatelessWidget {
  const _SecurityNotice({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
