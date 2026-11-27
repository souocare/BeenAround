import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/admin_user_actions_cubit.dart';
import '../../application/admin_user_actions_state.dart';

import '../../domain/admin_user.dart';
import '../../domain/admin_user_actions_repository.dart';

import '../pages/user_details_page.dart';

/// Opens the administrative details page for a selected account.
///
/// Returns true only when an account field was successfully mutated
/// during the current administrator session.
///
/// Password resets and session revocations do not require a list
/// refresh because they do not change the administrative user fields.
///
/// The route owns its AdminUserActionsCubit through BlocProvider.
/// Its lifecycle is managed automatically when the route is removed.
Future<bool> openUserDetails(
  BuildContext context, {
  required AdminUser user,
}) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final administrator = authState.user;

  if (!authState.isAuthenticated || administrator?.isAdmin != true) {
    return false;
  }

  // Capture dependencies before navigating.
  //
  // Providers below a Navigator may not be inherited by a new route.
  final repository = context.read<AdminUserActionsRepository>();

  final sessionGeneration = authCubit.sessionGeneration;
  final administratorId = administrator!.id;

  final navigator = Navigator.of(context);

  bool hasValidAdministratorSession() {
    final currentState = authCubit.state;
    final currentAdministrator = currentState.user;

    return authCubit.sessionGeneration == sessionGeneration &&
        currentState.isAuthenticated &&
        currentAdministrator != null &&
        currentAdministrator.isAdmin &&
        currentAdministrator.id == administratorId;
  }

  // Track confirmed mutations throughout this navigation.
  //
  // A later operation may replace the success state, so we cannot
  // determine whether the listing needs refreshing from the final
  // Cubit state alone.
  var hasConfirmedAccountMutation = false;

  late final MaterialPageRoute<void> route;

  route = MaterialPageRoute<void>(
    builder: (_) {
      if (!hasValidAdministratorSession()) {
        return const SizedBox.shrink();
      }

      return BlocProvider<AuthCubit>.value(
        value: authCubit,
        child: BlocListener<AuthCubit, AuthState>(
          bloc: authCubit,
          listenWhen: (_, __) => !hasValidAdministratorSession(),
          listener: (_, _) {
            final routeNavigator = route.navigator;

            if (routeNavigator != null) {
              routeNavigator.removeRoute(route);
            }
          },
          child: BlocProvider<AdminUserActionsCubit>(
            lazy: false,
            create: (_) => AdminUserActionsCubit(
              user: user,
              repository: repository,
              authCubit: authCubit,
            ),
            child: BlocListener<AdminUserActionsCubit, AdminUserActionsState>(
              listener: (_, state) {
                // Never accept mutations from an invalidated
                // administrator session.
                if (!hasValidAdministratorSession()) {
                  return;
                }

                // Only server-confirmed operations matter.
                if (state.phase != AdminUserActionsPhase.success) {
                  return;
                }

                // The response must belong to the selected account.
                if (state.user?.id != user.id) {
                  return;
                }

                switch (state.action) {
                  case AdminUserAction.changeActiveStatus:
                  case AdminUserAction.changeAdminStatus:
                    hasConfirmedAccountMutation = true;

                  case AdminUserAction.resetPassword:
                  case AdminUserAction.revokeSessions:
                  case null:
                    break;
                }
              },
              child: const UserDetailsPage(),
            ),
          ),
        ),
      );
    },
  );

  await navigator.push(route);

  // The navigation result no longer waits for manual Cubit cleanup.
  //
  // BlocProvider owns the Cubit and handles its disposal when
  // the route leaves the widget tree.
  return hasConfirmedAccountMutation && hasValidAdministratorSession();
}
