import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../application/instance_settings_cubit.dart';
import '../../domain/instance_settings_repository.dart';
import '../pages/instance_settings_page.dart';

/// Opens Instance Settings for the current authenticated administrator.
///
/// The route belongs exclusively to the authentication session that
/// opened it and is removed when that session becomes invalid.
///
/// The route owns its InstanceSettingsCubit through BlocProvider.
/// The backend remains authoritative for administrative permissions.
Future<void> openInstanceSettings(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (authCubit.isClosed ||
      !authState.isAuthenticated ||
      user?.isAdmin != true) {
    return;
  }

  final repository = context.read<InstanceSettingsRepository>();
  final sessionGeneration = authCubit.sessionGeneration;
  final userId = user!.id;
  final navigator = Navigator.of(context);

  var invalidated = false;
  var removalScheduled = false;

  bool hasValidAdministratorSession() {
    final currentState = authCubit.state;
    final currentUser = currentState.user;

    return !invalidated &&
        !authCubit.isClosed &&
        authCubit.sessionGeneration == sessionGeneration &&
        currentState.isAuthenticated &&
        currentUser != null &&
        currentUser.id == userId &&
        currentUser.isAdmin;
  }

  late final MaterialPageRoute<void> route;

  void invalidateRoute() {
    invalidated = true;

    if (removalScheduled) {
      return;
    }

    removalScheduled = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      removalScheduled = false;

      final routeNavigator = route.navigator;

      if (routeNavigator != null && route.isActive) {
        routeNavigator.removeRoute(route);
      }
    });

    WidgetsBinding.instance.ensureVisualUpdate();
  }

  route = MaterialPageRoute<void>(
    builder: (_) {
      if (!hasValidAdministratorSession()) {
        invalidateRoute();

        return const SizedBox.shrink();
      }

      return BlocProvider<InstanceSettingsCubit>(
        lazy: false,
        create: (_) =>
            InstanceSettingsCubit(repository: repository, authCubit: authCubit)
              ..loadSettings(),
        child: const InstanceSettingsPage(),
      );
    },
  );

  final subscription = authCubit.stream.listen((_) {
    if (!hasValidAdministratorSession()) {
      invalidateRoute();
    }
  }, onDone: invalidateRoute);

  try {
    if (!hasValidAdministratorSession()) {
      return;
    }

    await navigator.push(route);
  } finally {
    await subscription.cancel();
  }
}
