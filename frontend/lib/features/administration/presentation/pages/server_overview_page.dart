import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/admin_overview_cubit.dart';
import '../../application/admin_overview_state.dart';
import '../../domain/administration_failure.dart';

/// Displays aggregate information for the current administrator.
///
/// Authorization is enforced by the backend. This page only renders
/// data confirmed for the current authenticated administrator session.
class ServerOverviewPage extends StatelessWidget {
  const ServerOverviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Server Overview')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: BlocBuilder<AdminOverviewCubit, AdminOverviewState>(
              builder: (context, state) {
                switch (state.phase) {
                  case AdminOverviewPhase.initial:
                  case AdminOverviewPhase.loading:
                    return const Center(child: CircularProgressIndicator());

                  case AdminOverviewPhase.ready:
                    final overview = state.overview;

                    if (overview == null) {
                      return const _OverviewError(
                        message: 'Unable to load server information.',
                      );
                    }

                    return ListView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      children: [
                        Text(
                          'OVERVIEW',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.1,
                          ),
                        ),

                        const SizedBox(height: 12),

                        Card(
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Registered Users',
                                  style: theme.textTheme.titleMedium,
                                ),

                                const SizedBox(height: 16),

                                Text(
                                  overview.users?.registeredCount.toString() ??
                                      'Unavailable',
                                  style: theme.textTheme.headlineLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );

                  case AdminOverviewPhase.unauthorized:
                    return const _OverviewError(
                      icon: Icons.lock_outline,
                      message:
                          'Your session is no longer authorized to '
                          'access server administration.',
                    );

                  case AdminOverviewPhase.forbidden:
                    return const _OverviewError(
                      icon: Icons.admin_panel_settings_outlined,
                      message:
                          'You no longer have permission to '
                          'access server administration.',
                    );

                  case AdminOverviewPhase.failure:
                    return _OverviewError(
                      message: _failureMessage(state.failure),
                      onRetry: () {
                        context.read<AdminOverviewCubit>().loadOverview();
                      },
                    );
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  String _failureMessage(AdministrationFailure? failure) {
    switch (failure) {
      case AdministrationFailure.unavailable:
        return 'Unable to connect to the server. Please try again.';

      case AdministrationFailure.unexpected:
      case AdministrationFailure.unauthorized:
      case AdministrationFailure.forbidden:
      case null:
        return 'Unable to load server information.';
    }
  }
}

class _OverviewError extends StatelessWidget {
  const _OverviewError({
    required this.message,
    this.icon = Icons.error_outline,
    this.onRetry,
  });

  final String message;
  final IconData icon;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),

            const SizedBox(height: 16),

            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),

            if (onRetry != null) ...[
              const SizedBox(height: 20),

              FilledButton.tonal(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
