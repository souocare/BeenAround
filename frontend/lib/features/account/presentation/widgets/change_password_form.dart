import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/change_password_cubit.dart';
import '../../application/change_password_state.dart';
import '../../domain/account_repository.dart';

class ChangePasswordForm extends StatefulWidget {
  const ChangePasswordForm({super.key});

  @override
  State<ChangePasswordForm> createState() => _ChangePasswordFormState();
}

class _ChangePasswordFormState extends State<ChangePasswordForm> {
  final _formKey = GlobalKey<FormState>();

  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmPassword = false;

  @override
  void dispose() {
    _clearPasswords();

    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  void _clearPasswords() {
    _currentPasswordController.clear();
    _newPasswordController.clear();
    _confirmPasswordController.clear();
  }

  String? _validateCurrentPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter your current password.';
    }

    return null;
  }

  String? _validateNewPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter a new password.';
    }

    if (value.length < 12) {
      return 'Password must contain at least 12 characters.';
    }

    if (value.length > 1024) {
      return 'Password cannot exceed 1024 characters.';
    }

    return null;
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Confirm your new password.';
    }

    if (value != _newPasswordController.text) {
      return 'Passwords do not match.';
    }

    return null;
  }

  String _failureMessage(AccountFailure? failure) {
    return switch (failure) {
      AccountFailure.incorrectPassword => 'Your current password is incorrect.',
      AccountFailure.validation =>
        'The new password is not valid. '
            'Make sure it differs from your current password.',
      AccountFailure.unauthorized => 'Your session is no longer valid.',
      AccountFailure.unavailable =>
        'Unable to connect to the server. Please try again.',
      _ => 'Unable to change your password. Please try again.',
    };
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final cubit = context.read<ChangePasswordCubit>();

    if (cubit.state.isSubmitting) {
      return;
    }

    await cubit.changePassword(
      currentPassword: _currentPasswordController.text,
      newPassword: _newPasswordController.text,
    );

    if (!mounted) return;

    if (cubit.state.isSuccess) {
      _clearPasswords();
    }
  }

  Widget _buildSuccess(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),

        Align(
          alignment: Alignment.center,
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 42, color: colors.primary),
          ),
        ),

        const SizedBox(height: 28),

        Text(
          'Password updated',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),

        const SizedBox(height: 12),

        Text(
          'Your password has been changed successfully.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),

        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.shield_outlined, size: 22, color: colors.primary),

              const SizedBox(width: 12),

              Expanded(
                child: Text(
                  'Your other active sessions have been signed out '
                  'to protect your account.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 32),

        FilledButton(
          onPressed: () {
            Navigator.of(context).maybePop();
          },
          child: const Text('Done'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BlocListener<ChangePasswordCubit, ChangePasswordState>(
      listenWhen: (previous, current) {
        return previous.resetRevision != current.resetRevision;
      },
      listener: (context, state) {
        // Authentication changed or the operation was reset.
        _clearPasswords();
      },
      child: BlocBuilder<ChangePasswordCubit, ChangePasswordState>(
        builder: (context, state) {
          final submitting = state.isSubmitting;

          if (state.isSuccess) {
            return _buildSuccess(context);
          }

          return Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Change your password',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Choose a strong, unique password to protect '
                  'your BeenAround account.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 32),

                TextFormField(
                  controller: _currentPasswordController,
                  enabled: !submitting,
                  obscureText: !_showCurrentPassword,
                  maxLength: 1024,
                  buildCounter:
                      (
                        context, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) => null,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Current Password',
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),

                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.primary, width: 1.5),
                    ),

                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error),
                    ),

                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error, width: 1.5),
                    ),
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      tooltip: _showCurrentPassword
                          ? 'Hide current password'
                          : 'Show current password',
                      onPressed: submitting
                          ? null
                          : () {
                              setState(() {
                                _showCurrentPassword = !_showCurrentPassword;
                              });
                            },
                      icon: Icon(
                        _showCurrentPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: _validateCurrentPassword,
                ),

                const SizedBox(height: 12),

                TextFormField(
                  controller: _newPasswordController,
                  enabled: !submitting,
                  obscureText: !_showNewPassword,
                  maxLength: 1024,
                  buildCounter:
                      (
                        context, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) => null,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'New Password',
                    helperText: 'At least 12 characters.',
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),

                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.primary, width: 1.5),
                    ),

                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error),
                    ),

                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error, width: 1.5),
                    ),
                    prefixIcon: const Icon(Icons.key_outlined),
                    suffixIcon: IconButton(
                      tooltip: _showNewPassword
                          ? 'Hide new password'
                          : 'Show new password',
                      onPressed: submitting
                          ? null
                          : () {
                              setState(() {
                                _showNewPassword = !_showNewPassword;
                              });
                            },
                      icon: Icon(
                        _showNewPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: _validateNewPassword,
                ),

                const SizedBox(height: 12),

                TextFormField(
                  controller: _confirmPasswordController,
                  enabled: !submitting,
                  obscureText: !_showConfirmPassword,
                  maxLength: 1024,
                  buildCounter:
                      (
                        context, {
                        required currentLength,
                        required isFocused,
                        maxLength,
                      }) => null,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: submitting ? null : (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password',
                    filled: true,
                    fillColor: colors.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),

                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),

                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.primary, width: 1.5),
                    ),

                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error),
                    ),

                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: colors.error, width: 1.5),
                    ),
                    prefixIcon: const Icon(Icons.verified_user_outlined),
                    suffixIcon: IconButton(
                      tooltip: _showConfirmPassword
                          ? 'Hide password confirmation'
                          : 'Show password confirmation',
                      onPressed: submitting
                          ? null
                          : () {
                              setState(() {
                                _showConfirmPassword = !_showConfirmPassword;
                              });
                            },
                      icon: Icon(
                        _showConfirmPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: _validateConfirmPassword,
                ),

                if (state.hasError) ...[
                  const SizedBox(height: 16),

                  Text(
                    _failureMessage(state.failure),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ],

                const SizedBox(height: 28),

                FilledButton.icon(
                  onPressed: submitting ? null : _submit,
                  icon: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.lock_reset_outlined),
                  label: Text(
                    submitting ? 'Updating Password...' : 'Change Password',
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
