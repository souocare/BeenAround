import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../auth/application/auth_cubit.dart';
import '../../../auth/application/auth_state.dart';

import '../../application/continent_assignments_cubit.dart';
import '../../application/preferences_cubit.dart';
import '../../domain/continent_assignments_repository.dart';

import '../pages/country_count_page.dart';

/// Opens Country Count for the current authenticated session.
///
/// The route is removed when authentication changes, preventing
/// preferences from remaining visible after logout or account switching.
Future<void> openCountryCount(BuildContext context) async {
  final authCubit = context.read<AuthCubit>();

  if (!authCubit.state.isAuthenticated) {
    return;
  }

  final preferencesCubit = context.read<PreferencesCubit>();

  final repository = context.read<ContinentAssignmentsRepository>();

  final sessionGeneration = authCubit.sessionGeneration;

  final navigator = Navigator.of(context);

  late final MaterialPageRoute<void> route;

  route = MaterialPageRoute<void>(
    builder: (_) {
      if (authCubit.sessionGeneration != sessionGeneration ||
          !authCubit.state.isAuthenticated) {
        return const SizedBox.shrink();
      }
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
        child: MultiBlocProvider(
          providers: [
            // Reuse the authenticated preferences already loaded.
            BlocProvider<PreferencesCubit>.value(value: preferencesCubit),

            // Create continent state only while this page is open.
            BlocProvider<ContinentAssignmentsCubit>(
              lazy: false,
              create: (_) => ContinentAssignmentsCubit(
                repository: repository,
                authCubit: authCubit,
              )..loadAssignments(),
            ),
          ],
          child: const CountryCountPage(),
        ),
      );
    },
  );

  await navigator.push(route);
}
