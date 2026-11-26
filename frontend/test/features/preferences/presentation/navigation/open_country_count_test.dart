import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:beenaround/features/preferences/application/continent_assignments_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/domain/continent_assignment.dart';
import 'package:beenaround/features/preferences/domain/continent_assignments_repository.dart';
import 'package:beenaround/features/preferences/domain/preferences_repository.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/preferences/presentation/navigation/open_country_count.dart';
import 'package:beenaround/features/preferences/presentation/pages/country_count_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const secondUser = AuthenticatedUser(
  id: 'user-2',
  username: 'anotheruser',
  displayName: 'Another User',
  isAdmin: false,
);

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return testUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

class FakePreferencesRepository implements PreferencesRepository {
  @override
  Future<UserPreferences> getPreferences() async {
    return UserPreferences.defaults;
  }

  @override
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) async {
    return UserPreferences.defaults.copyWith(
      appearance: appearance,
      language: language,
      distanceUnit: distanceUnit,
      countryCountingSystem: countryCountingSystem,
    );
  }
}

class FakeContinentAssignmentsRepository
    implements ContinentAssignmentsRepository {
  Future<List<ContinentAssignment>> Function()? onGet;

  int getCalls = 0;

  @override
  Future<List<ContinentAssignment>> getAssignments() {
    getCalls++;

    return onGet?.call() ?? Future.value(const []);
  }

  @override
  Future<ContinentAssignment> setAssignment({
    required String countryCode,
    required String continent,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<ContinentAssignment> resetAssignment({required String countryCode}) {
    throw UnimplementedError();
  }
}

void main() {
  late FakeContinentAssignmentsRepository repository;
  late AuthCubit authCubit;
  late PreferencesCubit preferencesCubit;

  setUp(() async {
    repository = FakeContinentAssignmentsRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    preferencesCubit = PreferencesCubit(
      repository: FakePreferencesRepository(),
      authCubit: authCubit,
    );

    await preferencesCubit.loadPreferences();
  });

  tearDown(() async {
    await preferencesCubit.close();
    await authCubit.close();
  });

  Future<void> pumpNavigationHost(WidgetTester tester) async {
    await tester.pumpWidget(
      RepositoryProvider<ContinentAssignmentsRepository>.value(
        value: repository,
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthCubit>.value(value: authCubit),
            BlocProvider<PreferencesCubit>.value(value: preferencesCubit),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () {
                        unawaited(openCountryCount(context));
                      },
                      child: const Text('Open Country Count'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openPage(WidgetTester tester) async {
    await tester.tap(find.text('Open Country Count'));
    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsOneWidget);
  }

  testWidgets('opens Country Count for authenticated user', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.text('COUNTRY COUNTING SYSTEM'), findsOneWidget);
    expect(find.text('CONTINENT ASSIGNMENTS'), findsOneWidget);

    expect(repository.getCalls, 1);
  });

  testWidgets('reuses authenticated PreferencesCubit', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    final pageContext = tester.element(find.byType(CountryCountPage));

    expect(pageContext.read<PreferencesCubit>(), same(preferencesCubit));
  });

  testWidgets('closes Country Count when navigating back', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    final pageContext = tester.element(find.byType(CountryCountPage));

    final continentCubit = pageContext.read<ContinentAssignmentsCubit>();

    expect(continentCubit.isClosed, isFalse);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);

    expect(find.text('Open Country Count'), findsOneWidget);

    expect(continentCubit.isClosed, isTrue);
  });

  testWidgets('removes Country Count route after logout', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await tester.runAsync(() async {
      await authCubit.logout();
    });

    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);

    expect(find.text('Open Country Count'), findsOneWidget);
  });

  testWidgets('removes route when another user logs in', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);
  });

  testWidgets('removes route when same user logs in again', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);
  });

  testWidgets('does not navigate without authentication', (tester) async {
    // Close the authenticated test fixtures using real async execution.
    await tester.runAsync(() async {
      await preferencesCubit.close();
      await authCubit.close();
    });

    // Start a completely new, unauthenticated session.
    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    preferencesCubit = PreferencesCubit(
      repository: FakePreferencesRepository(),
      authCubit: authCubit,
    );

    expect(authCubit.state.isAuthenticated, isFalse);

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Country Count'));
    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);
    expect(repository.getCalls, 0);
  });

  testWidgets('does not restore route after pending response', (tester) async {
    final pending = Completer<List<ContinentAssignment>>();

    repository.onGet = () => pending.future;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Country Count'));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(CountryCountPage), findsOneWidget);

    expect(repository.getCalls, 1);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsNothing);

    pending.complete(const []);

    await tester.pump();

    expect(find.byType(CountryCountPage), findsNothing);

    expect(find.text('COUNTRY COUNTING SYSTEM'), findsNothing);
  });
}
