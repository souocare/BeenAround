import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../application/sessions_cubit.dart';
import '../../application/sessions_state.dart';
import '../../domain/auth_session.dart';
import '../../domain/sessions_failure.dart';
import '../widgets/session_card.dart';
import '../widgets/session_revocation_dialog.dart';

class ActiveSessionsPage extends StatelessWidget {
  const ActiveSessionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocListener<SessionsCubit, SessionsState>(
      listenWhen: (previous, current) =>
          current.actionSuccess != null || current.actionFailure != null,
      listener: (context, state) {
        final success = state.actionSuccess;
        final failure = state.actionFailure;
        if (success == null && failure == null) return;

        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();

        if (success != null) {
          final message = switch (success) {
            SessionActionSuccess.revokedSession =>
              'Session revoked successfully.',
            SessionActionSuccess.revokedOthers =>
              'Other sessions signed out successfully.',
          };
          messenger.showSnackBar(
            SnackBar(
              content: Text(message),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }

        final message = switch (failure!) {
          SessionsFailure.unauthorized => 'Your session is no longer valid.',
          SessionsFailure.notFound => 'This session is no longer available.',
          SessionsFailure.currentSession =>
            'Use Sign Out to end your current session.',
          SessionsFailure.unavailable =>
            'Unable to connect to the server. Please try again.',
          SessionsFailure.unexpected =>
            'Something went wrong. Please try again.',
        };
        messenger.showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Theme.of(context).colorScheme.errorContainer,
          ),
        );
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Active Sessions'),
          actions: [
            BlocBuilder<SessionsCubit, SessionsState>(
              builder: (context, state) {
                return IconButton(
                  tooltip: 'Refresh sessions',
                  onPressed: state.isLoading || state.isRevoking
                      ? null
                      : () => context.read<SessionsCubit>().loadSessions(),
                  icon: const Icon(Icons.refresh),
                );
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: BlocBuilder<SessionsCubit, SessionsState>(
                builder: (context, state) {
                  if (state.isLoading && !state.hasSessions) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state.hasError && !state.hasSessions) {
                    return _SessionsLoadError(
                      onRetry: () =>
                          context.read<SessionsCubit>().loadSessions(),
                    );
                  }
                  if (!state.hasSessions && !state.isReady) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _SessionsContent(state: state);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SessionsContent extends StatelessWidget {
  const _SessionsContent({required this.state});

  final SessionsState state;

  Future<void> _confirmRevokeSession(
    BuildContext context,
    AuthSession session,
  ) async {
    if (session.isCurrent) return;

    final cubit = context.read<SessionsCubit>();
    final authCubit = context.read<AuthCubit>();
    final sessionGeneration = authCubit.sessionGeneration;
    final userId = authCubit.state.user?.id;

    if (!authCubit.state.isAuthenticated || userId == null) return;

    final confirmed = await showSessionRevocationDialog(
      context,
      scope: SessionRevocationScope.individual,
    );

    if (!confirmed || !context.mounted) return;
    if (authCubit.sessionGeneration != sessionGeneration ||
        !authCubit.state.isAuthenticated ||
        authCubit.state.user?.id != userId) {
      return;
    }

    await cubit.revokeSession(session.id);
  }

  Future<void> _confirmRevokeOthers(BuildContext context) async {
    final cubit = context.read<SessionsCubit>();
    final authCubit = context.read<AuthCubit>();
    final sessionGeneration = authCubit.sessionGeneration;
    final userId = authCubit.state.user?.id;

    if (!authCubit.state.isAuthenticated || userId == null) return;

    final confirmed = await showSessionRevocationDialog(
      context,
      scope: SessionRevocationScope.allOthers,
    );

    if (!confirmed || !context.mounted) return;
    if (authCubit.sessionGeneration != sessionGeneration ||
        !authCubit.state.isAuthenticated ||
        authCubit.state.user?.id != userId) {
      return;
    }

    await cubit.revokeAllOtherSessions();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    AuthSession? currentSession;
    final otherSessions = <AuthSession>[];
    for (final session in state.sessions) {
      if (session.isCurrent) {
        currentSession = session;
      } else {
        otherSessions.add(session);
      }
    }

    return RefreshIndicator(
      onRefresh: () => context.read<SessionsCubit>().loadSessions(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        children: [
          Text(
            'Your sessions',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Review where you\'re signed in to BeenAround '
            'and manage access to your account.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (state.isLoading) ...[
            const SizedBox(height: 20),
            const LinearProgressIndicator(),
          ],
          if (state.hasError) ...[
            const SizedBox(height: 20),
            _SessionsRefreshError(
              onRetry: () => context.read<SessionsCubit>().loadSessions(),
            ),
          ],
          const SizedBox(height: 32),
          const _SectionHeading(title: 'CURRENT SESSION'),
          const SizedBox(height: 12),
          if (currentSession != null)
            SessionCard(session: currentSession)
          else
            const _EmptyCurrentSession(),
          const SizedBox(height: 32),
          Row(
            children: [
              const Expanded(child: _SectionHeading(title: 'OTHER SESSIONS')),
              Text(
                '${otherSessions.length}',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (otherSessions.isEmpty)
            const _EmptyOtherSessions()
          else
            ...otherSessions.map(
              (session) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SessionCard(
                  session: session,
                  isRevoking: state.revokingSessionId == session.id,
                  actionsEnabled: !state.isLoading && !state.isRevoking,
                  onRevoke: () => _confirmRevokeSession(context, session),
                ),
              ),
            ),
          if (otherSessions.isNotEmpty) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: state.isLoading || state.isRevoking
                  ? null
                  : () => _confirmRevokeOthers(context),
              icon: state.revokingOthers
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.logout_outlined),
              label: Text(
                state.revokingOthers
                    ? 'Signing Out Other Sessions...'
                    : 'Sign Out Other Sessions',
              ),
              style: OutlinedButton.styleFrom(foregroundColor: colors.error),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Session activity reflects the last recorded '
                  'authentication activity, which may not '
                  'include every request.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      title,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _EmptyCurrentSession extends StatelessWidget {
  const _EmptyCurrentSession();

  @override
  Widget build(BuildContext context) {
    return const _EmptySessionCard(
      icon: Icons.info_outline,
      message: 'Current session information is not available.',
    );
  }
}

class _EmptyOtherSessions extends StatelessWidget {
  const _EmptyOtherSessions();

  @override
  Widget build(BuildContext context) {
    return const _EmptySessionCard(
      icon: Icons.verified_user_outlined,
      message: 'No other active sessions.',
    );
  }
}

class _EmptySessionCard extends StatelessWidget {
  const _EmptySessionCard({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            Icon(icon, color: colors.onSurfaceVariant, size: 28),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionsLoadError extends StatelessWidget {
  const _SessionsLoadError({required this.onRetry});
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
              'Unable to load sessions',
              style: theme.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'We couldn\'t retrieve your active sessions. '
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

class _SessionsRefreshError extends StatelessWidget {
  const _SessionsRefreshError({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Text('Unable to refresh active sessions.')),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}
