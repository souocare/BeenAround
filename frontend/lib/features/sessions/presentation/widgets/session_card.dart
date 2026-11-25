import 'package:flutter/material.dart';

import '../../domain/auth_session.dart';

class SessionCard extends StatelessWidget {
  const SessionCard({
    required this.session,
    this.isRevoking = false,
    this.actionsEnabled = true,
    this.onRevoke,
    super.key,
  });

  final AuthSession session;
  final bool isRevoking;
  final bool actionsEnabled;
  final VoidCallback? onRevoke;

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
                            fontWeight: FontWeight.w600,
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

            if (!session.isCurrent && onRevoke != null) ...[
              const SizedBox(height: 20),

              Align(
                alignment: Alignment.centerRight,
                child: isRevoking
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : TextButton.icon(
                        onPressed: actionsEnabled ? onRevoke : null,
                        icon: const Icon(Icons.logout_outlined, size: 18),
                        label: const Text('Revoke Session'),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.error,
                        ),
                      ),
              ),
            ],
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
