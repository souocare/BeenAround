import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../application/personal_import_cubit.dart';
import '../../application/personal_import_state.dart';
import '../../domain/personal_import_file_picker.dart';
import '../../domain/personal_import_repository.dart';
import '../pages/personal_import_page.dart';

/// Opens personal data import for the current authenticated session.
///
/// Returns true when an import confirmation may have modified
/// personal data and the owning session remains valid.
///
/// The route is removed when its owning session becomes invalid.
Future<bool> openPersonalImport(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (authCubit.isClosed || !authState.isAuthenticated || user == null) {
    return false;
  }

  final repository = context.read<PersonalImportRepository>();
  final filePicker = context.read<PersonalImportFilePicker>();

  final sessionGeneration = authCubit.sessionGeneration;
  final userId = user.id;
  final navigator = Navigator.of(context);

  var invalidated = false;
  var removalScheduled = false;

  PersonalImportCubit? importCubit;

  bool hasValidSession() {
    final currentState = authCubit.state;

    return !invalidated &&
        !authCubit.isClosed &&
        authCubit.sessionGeneration == sessionGeneration &&
        currentState.isAuthenticated &&
        currentState.user?.id == userId;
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

      return BlocProvider<PersonalImportCubit>(
        lazy: false,
        create: (_) {
          final cubit = PersonalImportCubit(
            repository: repository,
            filePicker: filePicker,
            authCubit: authCubit,
          );

          importCubit = cubit;

          return cubit;
        },
        child: BlocListener<PersonalImportCubit, PersonalImportState>(
          listenWhen: (_, current) => current.isInvalidated,
          listener: (_, _) => invalidateRoute(),
          child: const PersonalImportPage(),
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
      return false;
    }

    await navigator.push(route);

    return hasValidSession() && (importCubit?.hasAttemptedImport ?? false);
  } finally {
    invalidated = true;

    await subscription.cancel();
  }
}
