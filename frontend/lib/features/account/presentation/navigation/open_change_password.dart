import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';
import '../../application/change_password_cubit.dart';
import '../../domain/account_repository.dart';
import '../pages/change_password_page.dart';

/// Opens Change Password only for the current authenticated session.
///
/// Removes the route if authentication changes while the page is open.
Future<void> openChangePassword(BuildContext context) async {
  final repository = context.read<AccountRepository>();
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
          final routeNavigator = route.navigator;

          if (routeNavigator != null) {
            routeNavigator.removeRoute(route);
          }
        },
        child: BlocProvider(
          create: (_) =>
              ChangePasswordCubit(repository: repository, authCubit: authCubit),
          child: const ChangePasswordPage(),
        ),
      );
    },
  );

  await navigator.push(route);
}
