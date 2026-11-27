import 'package:beenaround/features/administration/domain/admin_user_actions_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/user_management_cubit.dart';
import '../../domain/user_management_repository.dart';

import '../pages/user_management_page.dart';

/// Opens User Management only for the current authenticated administrator.
///
/// The route is removed if:
/// - The user logs out.
/// - The authenticated account changes.
/// - A new authentication session replaces the current one.
/// - The current user loses administrator privileges.
///
/// The backend remains authoritative for all administrative permissions.
Future<void> openUserManagement(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (!authState.isAuthenticated || user?.isAdmin != true) {
    return;
  }

  // Capture the repository before pushing the route.
  //
  // Providers registered below the application's Navigator are not
  // automatically available inside newly pushed routes.
  final repository = context.read<UserManagementRepository>();
  final actionsRepository = context.read<AdminUserActionsRepository>();

  final sessionGeneration = authCubit.sessionGeneration;
  final userId = user!.id;

  final navigator = Navigator.of(context);

  bool hasValidAdministratorSession() {
    final currentState = authCubit.state;
    final currentUser = currentState.user;

    return authCubit.sessionGeneration == sessionGeneration &&
        currentState.isAuthenticated &&
        currentUser != null &&
        currentUser.id == userId &&
        currentUser.isAdmin;
  }

  late final MaterialPageRoute<void> route;

  route = MaterialPageRoute<void>(
    builder: (_) {
      if (!hasValidAdministratorSession()) {
        return const SizedBox.shrink();
      }

      return MultiRepositoryProvider(
        providers: [
          RepositoryProvider<UserManagementRepository>.value(value: repository),
          RepositoryProvider<AdminUserActionsRepository>.value(
            value: actionsRepository,
          ),
        ],
        child: BlocProvider<AuthCubit>.value(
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
            child: BlocProvider<UserManagementCubit>(
              lazy: false,
              create: (_) => UserManagementCubit(
                repository: repository,
                authCubit: authCubit,
              )..loadUsers(),
              child: const UserManagementPage(),
            ),
          ),
        ),
      );
    },
  );

  await navigator.push(route);
}
