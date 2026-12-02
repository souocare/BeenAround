import 'dart:async';

import 'package:beenaround/features/account/domain/account.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:beenaround/features/account/presentation/navigation/open_personal_information.dart';
import 'package:beenaround/features/account/presentation/pages/personal_information_page.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const testAccount = Account(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  email: 'goncalo@example.com',
  isAdmin: false,
);

class FakeAccountRepository implements AccountRepository {
  Future<Account> Function()? onGet;

  int getCalls = 0;

  @override
  Future<Account> getAccount() {
    getCalls++;

    return onGet!();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    throw UnimplementedError();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    throw UnimplementedError();
  }
}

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

void main() {
  late FakeAccountRepository repository;
  late AuthCubit authCubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));
  });

  tearDown(() async {
    await authCubit.close();
  });

  Future<void> pumpNavigationHost(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AccountRepository>.value(value: repository),
        ],
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () {
                        openPersonalInformation(context);
                      },
                      child: const Text('Open Personal Information'),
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

  testWidgets('opens Personal Information', (tester) async {
    repository.onGet = () async => testAccount;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Personal Information'));
    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsOneWidget);

    expect(find.text('goncalo@example.com'), findsOneWidget);

    expect(repository.getCalls, 1);
  });

  testWidgets('closes Personal Information after logout', (tester) async {
    repository.onGet = () async => testAccount;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Personal Information'));
    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsOneWidget);

    // Run the asynchronous logout outside the fake-async test clock.
    await tester.runAsync(() async {
      await authCubit.logout();
    });

    // Process authentication state changes and route removal.
    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsNothing);

    expect(find.text('Open Personal Information'), findsOneWidget);
  });

  testWidgets('closes route when same user logs in again', (tester) async {
    repository.onGet = () async => testAccount;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Personal Information'));
    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsOneWidget);

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsNothing);
  });

  testWidgets('closes route when another user logs in', (tester) async {
    repository.onGet = () async => testAccount;

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Personal Information'));
    await tester.pumpAndSettle();

    await authCubit.acceptLogin(
      const LoginResult(
        user: AuthenticatedUser(
          id: 'user-2',
          username: 'anotheruser',
          displayName: 'Another User',
          isAdmin: false,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsNothing);
  });

  testWidgets('does not restore old account after pending request', (
    tester,
  ) async {
    final pending = Completer<Account>();

    repository.onGet = () => pending.future;

    await pumpNavigationHost(tester);

    // Open Personal Information with an HTTP request still pending.
    await tester.tap(find.text('Open Personal Information'));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(PersonalInformationPage), findsOneWidget);

    expect(repository.getCalls, 1);

    // Start a new authenticated session while the old request
    // is still pending. No logout or token storage is involved.
    await authCubit.acceptLogin(
      const LoginResult(
        user: AuthenticatedUser(
          id: 'user-2',
          username: 'anotheruser',
          displayName: 'Another User',
          isAdmin: false,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsNothing);

    // The old HTTP request completes after the session changed.
    pending.complete(testAccount);

    await tester.pump();

    expect(find.byType(PersonalInformationPage), findsNothing);

    expect(find.text('goncalo@example.com'), findsNothing);
  });

  testWidgets('does not navigate without authentication', (tester) async {
    repository.onGet = () async => testAccount;

    // Replace the authenticated Cubit with a fresh,
    // unauthenticated instance.
    await authCubit.close();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    expect(authCubit.state.isAuthenticated, isFalse);

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Personal Information'));

    await tester.pumpAndSettle();

    expect(find.byType(PersonalInformationPage), findsNothing);

    expect(repository.getCalls, 0);
  });
}
