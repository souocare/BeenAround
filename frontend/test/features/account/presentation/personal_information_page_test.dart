import 'dart:async';

import 'package:beenaround/features/account/application/account_cubit.dart';
import 'package:beenaround/features/account/domain/account.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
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
  displayName: 'Gonçalo Fonseca',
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
  late AccountCubit accountCubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    accountCubit = AccountCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await accountCubit.close();
    await authCubit.close();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: accountCubit,
          child: const PersonalInformationPage(),
        ),
      ),
    );
  }

  testWidgets('shows loading state while account is loading', (tester) async {
    final pending = Completer<Account>();

    repository.onGet = () => pending.future;

    final loading = accountCubit.loadAccount();

    await pumpPage(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    pending.complete(testAccount);
    await loading;

    await tester.pump();
  });

  testWidgets('shows account details after loading', (tester) async {
    repository.onGet = () async => testAccount;

    await accountCubit.loadAccount();

    await pumpPage(tester);

    expect(find.text('Personal Information'), findsOneWidget);
    expect(find.text('Your account'), findsOneWidget);
    expect(find.text('goncalo'), findsOneWidget);
    expect(find.text('Gonçalo Fonseca'), findsOneWidget);
    expect(find.text('goncalo@example.com'), findsOneWidget);
  });

  testWidgets('shows Not set for missing optional fields', (tester) async {
    repository.onGet = () async => const Account(
      id: 'user-1',
      username: 'goncalo',
      displayName: null,
      email: null,
      isAdmin: false,
    );

    await accountCubit.loadAccount();
    await pumpPage(tester);

    expect(find.text('Not set'), findsNWidgets(2));
  });

  testWidgets('shows error and retries loading', (tester) async {
    var shouldFail = true;

    repository.onGet = () async {
      if (shouldFail) {
        throw const AccountException(AccountFailure.unavailable);
      }

      return testAccount;
    };

    await accountCubit.loadAccount();
    await pumpPage(tester);

    expect(find.text('Unable to load account'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);

    shouldFail = false;

    await tester.tap(find.text('Try Again'));
    await tester.pump();

    expect(repository.getCalls, 2);

    await tester.pumpAndSettle();

    expect(find.text('goncalo@example.com'), findsOneWidget);
  });
}
