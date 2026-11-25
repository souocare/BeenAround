import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

enum SessionRevocationScope { individual, allOthers }

/// Confirms a revocation only while the original authentication is valid.
///
/// If authentication changes, the dialog route is removed, not whichever
/// route happens to be at the top of the navigator.
Future<bool> showSessionRevocationDialog(
  BuildContext context, {
  required SessionRevocationScope scope,
}) async {
  final authCubit = context.read<AuthCubit>();
  final sessionGeneration = authCubit.sessionGeneration;
  final userId = authCubit.state.user?.id;

  if (!authCubit.state.isAuthenticated || userId == null) return false;

  bool authenticationChanged(AuthState state) {
    return authCubit.sessionGeneration != sessionGeneration ||
        !state.isAuthenticated ||
        state.user?.id != userId;
  }

  final isIndividual = scope == SessionRevocationScope.individual;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return BlocListener<AuthCubit, AuthState>(
        bloc: authCubit,
        listener: (listenerContext, state) {
          if (!authenticationChanged(state)) return;

          final dialogRoute = ModalRoute.of(listenerContext);
          final navigator = dialogRoute?.navigator;

          if (dialogRoute != null &&
              dialogRoute.isActive &&
              navigator != null) {
            navigator.removeRoute(dialogRoute);
          }
        },
        child: AlertDialog(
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
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(
                  dialogContext,
                ).pop(!authenticationChanged(authCubit.state));
              },
              child: Text(isIndividual ? 'Revoke Session' : 'Sign Out Others'),
            ),
          ],
        ),
      );
    },
  );

  return confirmed == true && !authenticationChanged(authCubit.state);
}
