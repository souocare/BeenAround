import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/sessions_cubit.dart';
import '../../domain/sessions_repository.dart';

import '../pages/active_sessions_page.dart';

/// Opens Active Sessions for the current authenticated session.
///
/// The route is removed when authentication changes, preventing
/// session information from remaining visible after logout or
/// account switching.
Future<void> openActiveSessions(BuildContext context) async {
  final repository = context.read<SessionsRepository>();
  final authCubit = context.read<AuthCubit>();

  if (!authCubit.state.isAuthenticated) {
    return;
  }

  final sessionGeneration = authCubit.sessionGeneration;
  final navigator = Navigator.of(context);

  late final MaterialPageRoute<void> route;

  route = MaterialPageRoute<void>(
    builder: (_) {
      return BlocListener<AuthCubit, AuthState>(
        bloc: authCubit,
        listenWhen: (_, current) {
          return authCubit.sessionGeneration != sessionGeneration ||
              !current.isAuthenticated;
        },
        listener: (_, _) {
          // Remove this specific route rather than popping
          // whichever route is currently on top.
          final routeNavigator = route.navigator;

          if (routeNavigator != null) {
            routeNavigator.removeRoute(route);
          }
        },
        child: BlocProvider(
          create: (_) =>
              SessionsCubit(repository: repository, authCubit: authCubit)
                ..loadSessions(),
          child: const ActiveSessionsPage(),
        ),
      );
    },
  );

  await navigator.push(route);
}
