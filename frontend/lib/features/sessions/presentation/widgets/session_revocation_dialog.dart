import 'package:flutter/material.dart';

enum SessionRevocationScope { individual, allOthers }

Future<bool> showSessionRevocationDialog(
  BuildContext context, {
  required SessionRevocationScope scope,
}) async {
  final isIndividual = scope == SessionRevocationScope.individual;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(
          isIndividual ? 'Revoke Session?' : 'Sign Out Other Sessions?',
        ),
        content: Text(
          isIndividual
              ? 'This session will be signed out of BeenAround. '
                    'The device will need to sign in again to '
                    'continue using your account.'
              : 'All other active sessions will be signed out. '
                    'Your current session will remain active.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(false);
            },
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(isIndividual ? 'Revoke Session' : 'Sign Out Others'),
          ),
        ],
      );
    },
  );

  return confirmed ?? false;
}
