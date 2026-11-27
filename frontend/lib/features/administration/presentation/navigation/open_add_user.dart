import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/create_admin_user_cubit.dart';

import '../../domain/admin_user.dart';
import '../../domain/user_management_repository.dart';

import '../pages/add_user_page.dart';

/// Opens the administrative account creation form.
///
/// Requires an authenticated administrator.
///
/// The route is removed if the authentication session changes,
/// the account changes, or administrator privileges are lost.
///
/// Returns the server-confirmed account only after successful creation.
Future<AdminUser?> openAddUser(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (!authState.isAuthenticated || user?.isAdmin != true) {
    return null;
  }

  // Capture dependencies before pushing the route.
  //
  // Providers below a Navigator are not necessarily inherited by
  // subsequently pushed routes.
  final repository = context.read<UserManagementRepository>();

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

  late final MaterialPageRoute<AdminUser> route;

  route = MaterialPageRoute<AdminUser>(
    builder: (_) {
      if (!hasValidAdministratorSession()) {
        return const SizedBox.shrink();
      }

      return BlocListener<AuthCubit, AuthState>(
        bloc: authCubit,
        listenWhen: (_, __) => !hasValidAdministratorSession(),
        listener: (_, _) {
          final routeNavigator = route.navigator;

          if (routeNavigator != null) {
            routeNavigator.removeRoute(route);
          }
        },
        child: BlocProvider<CreateAdminUserCubit>(
          lazy: false,
          create: (_) => CreateAdminUserCubit(
            repository: repository,
            authCubit: authCubit,
          ),
          child: const AddUserPage(),
        ),
      );
    },
  );

  return navigator.push(route);
}
