import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/account_cubit.dart';
import '../../application/account_state.dart';
import '../../domain/account.dart';
import '../widgets/personal_information_editor.dart';

class PersonalInformationPage extends StatelessWidget {
  const PersonalInformationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Personal Information')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: BlocBuilder<AccountCubit, AccountState>(
              builder: (context, state) {
                final account = state.account;

                if (state.isLoading && account == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (account == null && state.hasError) {
                  return _AccountLoadError(
                    failure: state.failure,
                    onRetry: () {
                      context.read<AccountCubit>().loadAccount();
                    },
                  );
                }

                if (account == null) {
                  return const Center(child: CircularProgressIndicator());
                }

                return _AccountDetails(
                  account: account,
                  isRefreshing: state.isLoading,
                  hasRefreshError: state.hasError,
                  onRetry: () {
                    context.read<AccountCubit>().loadAccount();
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountDetails extends StatefulWidget {
  const _AccountDetails({
    required this.account,
    required this.isRefreshing,
    required this.hasRefreshError,
    required this.onRetry,
  });

  final Account account;
  final bool isRefreshing;
  final bool hasRefreshError;
  final VoidCallback onRetry;

  @override
  State<_AccountDetails> createState() => _AccountDetailsState();
}

class _AccountDetailsState extends State<_AccountDetails> {
  bool _isEditing = false;

  void _startEditing() {
    setState(() {
      _isEditing = true;
    });
  }

  void _stopEditing() {
    setState(() {
      _isEditing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: _isEditing
          ? PersonalInformationEditor(
              account: widget.account,
              onCancel: _stopEditing,
              onSaved: _stopEditing,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Your account',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Review the personal information associated '
                  'with your BeenAround account.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 32),

                _AccountInformationCard(account: widget.account),

                if (widget.isRefreshing) ...[
                  const SizedBox(height: 20),
                  const LinearProgressIndicator(),
                ],

                if (widget.hasRefreshError) ...[
                  const SizedBox(height: 20),
                  _AccountRefreshError(onRetry: widget.onRetry),
                ],

                const SizedBox(height: 28),

                FilledButton.icon(
                  onPressed: widget.isRefreshing ? null : _startEditing,
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit Information'),
                ),

                const SizedBox(height: 24),

                Text(
                  'Your account information is private and '
                  'is not included in your public travel history.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
    );
  }
}

class _AccountInformationCard extends StatelessWidget {
  const _AccountInformationCard({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AccountInformationRow(
            label: 'Username',
            value: account.username,
            icon: Icons.alternate_email,
          ),

          _divider(context),

          _AccountInformationRow(
            label: 'Display Name',
            value: account.displayName,
            icon: Icons.badge_outlined,
          ),

          _divider(context),

          _AccountInformationRow(
            label: 'Email Address',
            value: account.email,
            icon: Icons.mail_outline,
          ),
        ],
      ),
    );
  }

  Widget _divider(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 56,
      color: Theme.of(
        context,
      ).colorScheme.outlineVariant.withValues(alpha: 0.5),
    );
  }
}

class _AccountInformationRow extends StatelessWidget {
  const _AccountInformationRow({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String? value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final hasValue = value != null && value!.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: colors.primary),

          const SizedBox(width: 18),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 6),

                SelectableText(
                  hasValue ? value! : 'Not set',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    color: hasValue
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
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

class _AccountLoadError extends StatelessWidget {
  const _AccountLoadError({required this.failure, required this.onRetry});

  final Object? failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: colors.error),

            const SizedBox(height: 16),

            Text(
              'Unable to load account',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 8),

            Text(
              'We couldn\'t retrieve your account information. '
              'Please try again.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 24),

            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRefreshError extends StatelessWidget {
  const _AccountRefreshError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Text('Unable to refresh account information.')),

        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
