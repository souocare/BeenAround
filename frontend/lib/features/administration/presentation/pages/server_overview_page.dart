import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/admin_overview_cubit.dart';
import '../../application/admin_overview_state.dart';
import '../../domain/admin_overview.dart';
import '../../domain/administration_failure.dart';
import '../widgets/server_overview/server_overview_dashboard.dart';

/// Displays aggregate information for the current administrator.
///
/// Authorization is enforced by the backend. This page only renders
/// data confirmed for the current authenticated administrator session.
class ServerOverviewPage extends StatelessWidget {
  const ServerOverviewPage({super.key});

  static const _maximumContentWidth = 1120.0;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AdminOverviewCubit, AdminOverviewState>(
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Server Overview'),
            actions: [
              if (state.hasOverview)
                IconButton(
                  tooltip: 'Refresh',
                  onPressed: state.isBusy
                      ? null
                      : () {
                          context.read<AdminOverviewCubit>().loadOverview();
                        },
                  icon: const Icon(Icons.refresh),
                ),
            ],
          ),
          body: SafeArea(child: _buildBody(context, state)),
        );
      },
    );
  }

  Widget _buildBody(BuildContext context, AdminOverviewState state) {
    switch (state.phase) {
      case AdminOverviewPhase.initial:
      case AdminOverviewPhase.loading:
        return const Center(child: CircularProgressIndicator());

      case AdminOverviewPhase.ready:
      case AdminOverviewPhase.refreshing:
      case AdminOverviewPhase.refreshFailure:
        final overview = state.overview;

        if (overview == null) {
          return const _OverviewError(
            message: 'Unable to load server information.',
          );
        }

        return _buildOverview(context, state, overview);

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
  }

  Widget _buildOverview(
    BuildContext context,
    AdminOverviewState state,
    AdminOverview overview,
  ) {
    final cubit = context.read<AdminOverviewCubit>();

    return Column(
      children: [
        SizedBox(
          height: 4,
          child: state.isRefreshing
              ? const LinearProgressIndicator(
                  semanticsLabel: 'Refreshing server information',
                )
              : null,
        ),

        Expanded(
          child: RefreshIndicator(
            onRefresh: cubit.loadOverview,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: AppSpacing.xl,
              ),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: _maximumContentWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (state.hasRefreshFailure) ...[
                          _RefreshFailureNotice(
                            onRetry: () {
                              cubit.loadOverview();
                            },
                          ),

                          const SizedBox(height: AppSpacing.xl),
                        ],

                        ServerOverviewDashboard(overview: overview),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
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

class _RefreshFailureNotice extends StatelessWidget {
  const _RefreshFailureNotice({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Semantics(
      liveRegion: true,
      child: Card(
        margin: EdgeInsets.zero,
        color: colors.errorContainer,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline, color: colors.onErrorContainer),

                  const SizedBox(width: AppSpacing.md),

                  Expanded(
                    child: Text(
                      'Unable to refresh',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: AppSpacing.sm),

              Text(
                'Showing previously loaded server information.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  foregroundColor: colors.onErrorContainer,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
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
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 512),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),

              const SizedBox(height: AppSpacing.lg),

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
      ),
    );
  }
}
