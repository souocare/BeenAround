import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/account_cubit.dart';
import '../../domain/account_repository.dart';

import '../pages/personal_information_page.dart';

/// Opens Personal Information for the current authenticated session.
///
/// The route is removed when authentication changes so that personal
/// account information cannot remain visible in an obsolete session.
Future<void> openPersonalInformation(BuildContext context) async {
  final repository = context.read<AccountRepository>();
  final authCubit = context.read<AuthCubit>();

  if (!authCubit.state.isAuthenticated) {
    return;
  }

  final sessionGeneration = authCubit.sessionGeneration;

  final navigator = Navigator.of(context);

  late final MaterialPageRoute<void> route;

  route = MaterialPageRoute<void>(
    builder: (routeContext) {
      return BlocListener<AuthCubit, AuthState>(
        bloc: authCubit,
        listenWhen: (previous, current) {
          return authCubit.sessionGeneration != sessionGeneration ||
              !current.isAuthenticated;
        },
        listener: (context, state) {
          // Remove this exact route rather than popping whichever
          // route happens to be on top of the Navigator.
          final routeNavigator = route.navigator;

          if (routeNavigator != null) {
            routeNavigator.removeRoute(route);
          }
        },
        child: BlocProvider(
          create: (_) =>
              AccountCubit(repository: repository, authCubit: authCubit)
                ..loadAccount(),
          child: const PersonalInformationPage(),
        ),
      );
    },
  );

  await navigator.push(route);
}
