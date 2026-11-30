import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../application/personal_export_cubit.dart';
import '../../application/personal_export_state.dart';
import '../../data/delivery/personal_export_delivery_factory.dart';
import '../../domain/personal_export_repository.dart';
import '../pages/personal_export_page.dart';

/// Opens personal data export for the current authenticated session.
///
/// The route is removed when its owning session becomes invalid.
Future<void> openPersonalExport(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();
  final authState = authCubit.state;
  final user = authState.user;

  if (authCubit.isClosed || !authState.isAuthenticated || user == null) {
    return;
  }

  final repository = context.read<PersonalExportRepository>();
  final sessionGeneration = authCubit.sessionGeneration;
  final userId = user.id;
  final navigator = Navigator.of(context);

  var invalidated = false;
  var removalScheduled = false;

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
    builder: (routeContext) {
      if (!hasValidSession()) {
        invalidateRoute();

        return const SizedBox.shrink();
      }

      final delivery = createPersonalExportDelivery(
        sharePositionOrigin: () {
          if (!routeContext.mounted) {
            throw StateError('Export route is no longer mounted.');
          }

          final renderObject = routeContext.findRenderObject();

          if (renderObject is! RenderBox ||
              !renderObject.hasSize ||
              !renderObject.attached) {
            throw StateError('Export route has no valid layout.');
          }

          return renderObject.localToGlobal(Offset.zero) & renderObject.size;
        },
      );

      return BlocProvider<PersonalExportCubit>(
        lazy: false,
        create: (_) => PersonalExportCubit(
          repository: repository,
          delivery: delivery,
          authCubit: authCubit,
        ),
        child: BlocListener<PersonalExportCubit, PersonalExportState>(
          listenWhen: (_, current) => current.isInvalidated,
          listener: (_, _) => invalidateRoute(),
          child: const PersonalExportPage(),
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
