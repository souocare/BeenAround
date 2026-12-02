import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/delete_account_cubit.dart';
import '../../application/delete_account_state.dart';
import '../../domain/account_repository.dart';
import '../navigation/open_personal_export.dart';

class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();

  bool _showPassword = false;
  bool _confirming = false;
  bool _openingExport = false;

  DialogRoute<bool>? _confirmationRoute;

  @override
  void dispose() {
    _removeConfirmation();

    _passwordController.clear();
    _passwordController.dispose();

    super.dispose();
  }

  void _removeConfirmation() {
    final route = _confirmationRoute;

    _confirmationRoute = null;

    if (route == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;

      if (navigator != null && route.isActive) {
        navigator.removeRoute(route);
      }
    });

    WidgetsBinding.instance.ensureVisualUpdate();
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Enter your current password.';
    }

    if (value.runes.length > 1024) {
      return 'Password cannot exceed 1024 characters.';
    }

    return null;
  }

  Future<void> _openExport() async {
    final cubit = context.read<DeleteAccountCubit>();

    if (_openingExport ||
        _confirming ||
        !cubit.state.canSubmit ||
        !cubit.hasValidSession) {
      return;
    }

    _passwordController.clear();

    setState(() {
      _openingExport = true;
    });

    try {
      await openPersonalExport(context);
    } finally {
      if (mounted) {
        setState(() {
          _openingExport = false;
        });
      }
    }
  }

  Future<void> _confirmDeletion() async {
    final cubit = context.read<DeleteAccountCubit>();

    if (_confirming ||
        _openingExport ||
        !cubit.state.canSubmit ||
        !cubit.hasValidSession) {
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _confirming = true;
    });

    final route = DialogRoute<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final colors = Theme.of(dialogContext).colorScheme;

        return AlertDialog.adaptive(
          title: const Text('Permanently delete your account?'),
          content: const Text(
            'Your account and personal travel history will be '
            'permanently deleted from this server. You will be '
            'signed out of all your devices.\n\n'
            'This action cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: colors.error),
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Delete Account'),
            ),
          ],
        );
      },
    );

    _confirmationRoute = route;

    try {
      final confirmed = await Navigator.of(context).push(route);

      if (!mounted ||
          confirmed != true ||
          !cubit.hasValidSession ||
          !cubit.state.canSubmit) {
        return;
      }

      final password = _passwordController.text;

      _passwordController.clear();

      await cubit.deleteAccount(currentPassword: password);
    } finally {
      if (identical(_confirmationRoute, route)) {
        _confirmationRoute = null;
      }

      if (mounted) {
        setState(() {
          _confirming = false;
          _showPassword = false;
        });
      }
    }
  }

  String _failureMessage(AccountDeletionFailure? failure) {
    return switch (failure) {
      AccountDeletionFailure.incorrectPassword =>
        'Your current password is incorrect.',

      AccountDeletionFailure.lastActiveAdministrator =>
        'You are the last active administrator of this server. '
            'Another active administrator must exist before '
            'you can delete your account.',

      AccountDeletionFailure.unauthorized =>
        'Your session could not be authorized. '
            'Please sign in again if necessary.',

      AccountDeletionFailure.forbidden =>
        'The server rejected this request for security reasons.',

      AccountDeletionFailure.validation => 'Enter a valid current password.',

      AccountDeletionFailure.unavailable =>
        'Unable to connect to the server. Please try again.',

      AccountDeletionFailure.uncertainOutcome =>
        'The server did not confirm whether your account was deleted. '
            'Check your connection and account status before trying again.',

      AccountDeletionFailure.unexpected ||
      null => 'Unable to complete account deletion. Please try again.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BlocConsumer<DeleteAccountCubit, DeleteAccountState>(
      listenWhen: (_, current) => current.isInvalidated,
      listener: (_, _) {
        _passwordController.clear();
        _removeConfirmation();
      },
      builder: (context, state) {
        if (state.isInvalidated) {
          return const SizedBox.shrink();
        }

        final busy = state.isSubmitting || _confirming || _openingExport;

        return PopScope(
          canPop: !state.isSubmitting,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Delete Account'),
              automaticallyImplyLeading: !state.isSubmitting,
            ),
            body: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: AppSpacing.xl,
                    ),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _DeletionIntroduction(),

                          const SizedBox(height: AppSpacing.xxl),

                          const _DeletionContents(),

                          const SizedBox(height: AppSpacing.xl),

                          _DeletionSection(
                            title: 'Before you delete',
                            children: [
                              const Text(
                                'You can download a portable copy of '
                                'your travel history before deleting '
                                'your account.',
                              ),

                              const SizedBox(height: AppSpacing.md),

                              OutlinedButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => unawaited(_openExport()),
                                icon: const Icon(Icons.download_outlined),
                                label: const Text('Export My Data'),
                              ),
                            ],
                          ),

                          const SizedBox(height: AppSpacing.xl),

                          const _RetentionNotice(),

                          const SizedBox(height: AppSpacing.xl),

                          _DeletionSection(
                            title: 'Confirm your identity',
                            children: [
                              const Text(
                                'Enter your current password to '
                                'authorize account deletion.',
                              ),

                              const SizedBox(height: AppSpacing.lg),

                              TextFormField(
                                key: const Key('delete-account-password'),
                                controller: _passwordController,
                                enabled: !busy,
                                obscureText: !_showPassword,
                                autocorrect: false,
                                enableSuggestions: false,
                                maxLength: 1024,
                                buildCounter:
                                    (
                                      context, {
                                      required currentLength,
                                      required isFocused,
                                      maxLength,
                                    }) => null,
                                textInputAction: TextInputAction.done,
                                validator: _validatePassword,
                                onFieldSubmitted: busy
                                    ? null
                                    : (_) => unawaited(_confirmDeletion()),
                                decoration: InputDecoration(
                                  labelText: 'Current Password',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  filled: true,
                                  fillColor: colors.surfaceContainerHighest
                                      .withValues(alpha: 0.45),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.md,
                                    ),
                                    borderSide: BorderSide.none,
                                  ),
                                  suffixIcon: IconButton(
                                    tooltip: _showPassword
                                        ? 'Hide current password'
                                        : 'Show current password',
                                    onPressed: busy
                                        ? null
                                        : () {
                                            setState(() {
                                              _showPassword = !_showPassword;
                                            });
                                          },
                                    icon: Icon(
                                      _showPassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          if (state.hasFailure) ...[
                            const SizedBox(height: AppSpacing.lg),

                            Semantics(
                              liveRegion: true,
                              child: Container(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                decoration: BoxDecoration(
                                  color: colors.error.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.md,
                                  ),
                                  border: Border.all(
                                    color: colors.error.withValues(alpha: 0.25),
                                  ),
                                ),
                                child: Text(
                                  _failureMessage(state.failure),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: colors.error,
                                  ),
                                ),
                              ),
                            ),
                          ],

                          const SizedBox(height: AppSpacing.xxl),

                          FilledButton.icon(
                            key: const Key('delete-account-button'),
                            style: FilledButton.styleFrom(
                              backgroundColor: colors.error,
                              foregroundColor: colors.onError,
                            ),
                            onPressed: busy
                                ? null
                                : () => unawaited(_confirmDeletion()),
                            icon: state.isSubmitting
                                ? SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: colors.error,
                                      semanticsLabel: 'Deleting account',
                                    ),
                                  )
                                : const Icon(Icons.delete_outline),
                            label: Text(
                              state.isSubmitting
                                  ? 'Deleting Account…'
                                  : 'Delete My Account',
                            ),
                          ),

                          const SizedBox(height: AppSpacing.md),

                          Text(
                            'This action cannot be undone.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DeletionIntroduction extends StatelessWidget {
  const _DeletionIntroduction();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: colors.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadius.xl),
          ),
          child: Icon(
            Icons.person_remove_outlined,
            size: 38,
            color: colors.error,
          ),
        ),

        const SizedBox(height: AppSpacing.xl),

        Semantics(
          header: true,
          child: Text(
            'Permanent account deletion',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.sm),

        Text(
          'Deleting your account permanently removes your personal '
          'data from this BeenAround server.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _DeletionContents extends StatelessWidget {
  const _DeletionContents();

  @override
  Widget build(BuildContext context) {
    return const _DeletionSection(
      title: 'What will be deleted',
      children: [
        _DeletionItem(icon: Icons.person_outline, title: 'Account and profile'),
        _DeletionItem(icon: Icons.public, title: 'Country and city visits'),
        _DeletionItem(
          icon: Icons.flight_outlined,
          title: 'Flights and aviation history',
        ),
        _DeletionItem(
          icon: Icons.luggage_outlined,
          title: 'Trips and associated records',
        ),
        _DeletionItem(icon: Icons.home_outlined, title: 'Residence history'),
        _DeletionItem(
          icon: Icons.favorite_border,
          title: 'Wishlist destinations',
        ),
        _DeletionItem(icon: Icons.tune, title: 'Personal preferences'),
        _DeletionItem(
          icon: Icons.devices_outlined,
          title: 'All authentication sessions',
        ),
      ],
    );
  }
}

class _DeletionItem extends StatelessWidget {
  const _DeletionItem({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Icon(icon, size: 22, color: colors.onSurfaceVariant),

          const SizedBox(width: AppSpacing.lg),

          Expanded(child: Text(title)),
        ],
      ),
    );
  }
}

class _DeletionSection extends StatelessWidget {
  const _DeletionSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.sm,
            bottom: AppSpacing.sm,
          ),
          child: Semantics(
            header: true,
            child: Text(
              title.toUpperCase(),
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.6,
              ),
            ),
          ),
        ),

        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: colors.outline.withValues(alpha: 0.5)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ],
    );
  }
}

class _RetentionNotice extends StatelessWidget {
  const _RetentionNotice();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.tertiary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.tertiary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: colors.tertiary, size: 22),

          const SizedBox(width: AppSpacing.md),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Backups and data retention',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.tertiary,
                  ),
                ),

                const SizedBox(height: AppSpacing.sm),

                const Text(
                  'Your account is removed from the active database. '
                  'Existing server backups may retain copies according '
                  'to the instance operator’s retention policy.',
                ),

                const SizedBox(height: AppSpacing.sm),

                Text(
                  'Previously downloaded exports are not deleted '
                  'from your devices.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
