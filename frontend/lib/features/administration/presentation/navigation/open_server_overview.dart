import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/admin_overview_cubit.dart';
import '../../domain/administration_repository.dart';

import '../pages/server_overview_page.dart';

/// Opens Server Overview only for the current authenticated administrator.
///
/// The route is removed when authentication changes, the session changes,
/// or the current identity no longer has administrator privileges.
Future<void> openServerOverview(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (!authState.isAuthenticated || user?.isAdmin != true) {
    return;
  }

  final repository = context.read<AdministrationRepository>();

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

      return BlocListener<AuthCubit, AuthState>(
        bloc: authCubit,
        listenWhen: (_, __) => !hasValidAdministratorSession(),
        listener: (_, _) {
          final routeNavigator = route.navigator;

          if (routeNavigator != null) {
            routeNavigator.removeRoute(route);
          }
        },
        child: BlocProvider<AdminOverviewCubit>(
          lazy: false,
          create: (_) =>
              AdminOverviewCubit(repository: repository, authCubit: authCubit)
                ..loadOverview(),
          child: const ServerOverviewPage(),
        ),
      );
    },
  );

  await navigator.push(route);
}
