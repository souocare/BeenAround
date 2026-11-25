import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/sessions_cubit.dart';
import '../../application/sessions_state.dart';
import '../../domain/auth_session.dart';

class ActiveSessionsPage extends StatelessWidget {
  const ActiveSessionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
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
                    onRetry: () {
                      context.read<SessionsCubit>().loadSessions();
                    },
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
    );
  }
}

class _SessionsContent extends StatelessWidget {
  const _SessionsContent({required this.state});

  final SessionsState state;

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
              onRetry: () {
                context.read<SessionsCubit>().loadSessions();
              },
            ),
          ],

          const SizedBox(height: 32),

          const _SectionHeading(title: 'CURRENT SESSION'),

          const SizedBox(height: 12),

          if (currentSession != null)
            _SessionCard(session: currentSession)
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
                child: _SessionCard(session: session),
              ),
            ),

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
    final colors = theme.colorScheme;

    return Text(
      title,
      style: theme.textTheme.labelSmall?.copyWith(
        color: colors.onSurfaceVariant,
        fontWeight: FontWeight.w600,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final isWeb = session.type == AuthSessionType.web;

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isWeb
                        ? Icons.language_outlined
                        : Icons.phone_iphone_outlined,
                    color: colors.primary,
                  ),
                ),

                const SizedBox(width: 14),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isWeb ? 'Web Browser' : 'Mobile App',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),

                      if (session.isCurrent) ...[
                        const SizedBox(height: 4),

                        Text(
                          'This session',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                if (session.isCurrent)
                  Icon(
                    Icons.check_circle_outline,
                    color: colors.primary,
                    size: 22,
                  ),
              ],
            ),

            const SizedBox(height: 20),

            _SessionDetailRow(
              label: 'Signed in',
              value: _formatDate(session.createdAt),
            ),

            const SizedBox(height: 12),

            _SessionDetailRow(
              label: 'Last recorded activity',
              value: session.lastUsedAt == null
                  ? 'Not available'
                  : _formatDate(session.lastUsedAt!),
            ),

            const SizedBox(height: 12),

            _SessionDetailRow(
              label: 'Expires',
              value: _formatDate(session.expiresAt),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();

    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');

    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');

    return '$day/$month/${local.year} $hour:$minute';
  }
}

class _SessionDetailRow extends StatelessWidget {
  const _SessionDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),

        const SizedBox(width: 12),

        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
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
