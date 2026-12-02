import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../application/delete_account_cubit.dart';
import '../../application/delete_account_state.dart';
import '../../domain/account_repository.dart';
import '../../domain/personal_export_repository.dart';
import '../pages/delete_account_page.dart';

/// Opens account deletion for the current authenticated session.
///
/// Removes the route if its owning authentication session becomes invalid.
Future<void> openDeleteAccount(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (authCubit.isClosed || !authState.isAuthenticated || user == null) {
    return;
  }

  final repository = context.read<AccountRepository>();
  final exportRepository = context.read<PersonalExportRepository>();

  final sessionGeneration = authCubit.sessionGeneration;
  final userId = user.id;
  final navigator = Navigator.of(context);

  var invalidated = false;
  var removalScheduled = false;

  bool hasValidSession() {
    return !invalidated &&
        !authCubit.isClosed &&
        authCubit.sessionGeneration == sessionGeneration &&
        authCubit.state.isAuthenticated &&
        authCubit.state.user?.id == userId;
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
      if (!hasValidSession()) {
        invalidateRoute();
        return const SizedBox.shrink();
      }

      return RepositoryProvider<PersonalExportRepository>.value(
        value: exportRepository,
        child: BlocProvider<AuthCubit>.value(
          value: authCubit,
          child: BlocProvider<DeleteAccountCubit>(
            lazy: false,
            create: (_) => DeleteAccountCubit(
              repository: repository,
              authCubit: authCubit,
            ),
            child: BlocListener<DeleteAccountCubit, DeleteAccountState>(
              listenWhen: (_, current) => current.isInvalidated,
              listener: (_, _) => invalidateRoute(),
              child: const DeleteAccountPage(),
            ),
          ),
        ),
      );
    },
  );

  final subscription = authCubit.stream.listen((_) {
    if (!hasValidSession()) {
      invalidateRoute();
    }
  }, onDone: invalidateRoute);

  try {
    if (!hasValidSession()) {
      return;
    }

    await navigator.push(route);
  } finally {
    invalidated = true;

    await subscription.cancel();
  }
}
