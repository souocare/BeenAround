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
  Future<Account> Function(AccountUpdate update)? onUpdate;
  int updateCalls = 0;

  @override
  Future<Account> getAccount() {
    getCalls++;
    return onGet!();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    updateCalls++;

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('Update handler not configured.');
    }

    return handler(update);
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
  testWidgets('opens edit mode from account details', (tester) async {
    repository.onGet = () async => testAccount;

    await accountCubit.loadAccount();
    await pumpPage(tester);

    expect(find.text('Edit Information'), findsOneWidget);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    expect(find.text('Edit information'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);

    expect(find.byType(TextFormField), findsNWidgets(3));
  });
  testWidgets('disables save when account is unchanged', (tester) async {
    repository.onGet = () async => testAccount;

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    final saveButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Save Changes'),
    );

    expect(saveButton.onPressed, isNull);
  });
  testWidgets('sends only changed fields when saving', (tester) async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (update) async {
      expect(update.toJson(), {'display_name': 'Updated Name'});

      return const Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'Updated Name',
        email: 'goncalo@example.com',
        isAdmin: false,
      );
    };

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Display Name'),
      'Updated Name',
    );

    await tester.pump();

    final displayNameField = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Display Name'),
    );

    expect(displayNameField.controller?.text, 'Updated Name');

    final saveFinder = find.widgetWithText(FilledButton, 'Save Changes');

    final saveButton = tester.widget<FilledButton>(saveFinder);

    expect(
      saveButton.onPressed,
      isNotNull,
      reason: 'Save Changes should be enabled after editing.',
    );

    await tester.ensureVisible(saveFinder);
    await tester.pumpAndSettle();

    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);
    expect(accountCubit.state.account?.displayName, 'Updated Name');

    expect(find.text('Your account'), findsOneWidget);
    expect(find.text('Updated Name'), findsOneWidget);
  });
  testWidgets('sends null when clearing email', (tester) async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (update) async {
      expect(update.toJson(), {'email': null});

      return const Account(
        id: 'user-1',
        username: 'goncalo',
        displayName: 'Gonçalo Fonseca',
        email: null,
        isAdmin: false,
      );
    };

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email Address'),
      '',
    );

    await tester.pump();

    final emailField = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Email Address'),
    );

    expect(emailField.controller?.text, '');

    final saveFinder = find.widgetWithText(FilledButton, 'Save Changes');

    expect(
      tester.widget<FilledButton>(saveFinder).onPressed,
      isNotNull,
      reason: 'Clearing an existing email should enable Save Changes.',
    );

    await tester.ensureVisible(saveFinder);
    await tester.pumpAndSettle();

    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);
    expect(accountCubit.state.account?.email, isNull);
  });
  testWidgets('cancel discards changes without an API request', (tester) async {
    repository.onGet = () async => testAccount;

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Display Name'),
      'Unsaved Name',
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 0);
    expect(find.text('Your account'), findsOneWidget);
    expect(find.text('Gonçalo Fonseca'), findsOneWidget);
    expect(find.text('Unsaved Name'), findsNothing);
  });
  testWidgets('username conflict clears when submitted value changes', (
    tester,
  ) async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (_) async {
      throw const AccountException(AccountFailure.conflict, field: 'username');
    };

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    final usernameField = find.widgetWithText(TextFormField, 'Username');

    await tester.enterText(usernameField, 'existinguser');
    await tester.pump();

    final saveFinder = find.widgetWithText(FilledButton, 'Save Changes');

    await tester.ensureVisible(saveFinder);
    await tester.pumpAndSettle();

    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);

    expect(find.text('This username is already in use.'), findsOneWidget);

    // Correcting the rejected value must clear the visible conflict.
    await tester.enterText(usernameField, 'availableuser');
    await tester.pump();

    expect(find.text('This username is already in use.'), findsNothing);

    // Returning to the rejected value restores the warning.
    await tester.enterText(usernameField, 'existinguser');
    await tester.pump();

    expect(find.text('This username is already in use.'), findsOneWidget);

    // No additional request should be made while typing.
    expect(repository.updateCalls, 1);
  });
  testWidgets('email conflict clears when submitted value changes', (
    tester,
  ) async {
    repository.onGet = () async => testAccount;

    repository.onUpdate = (_) async {
      throw const AccountException(AccountFailure.conflict, field: 'email');
    };

    await accountCubit.loadAccount();
    await pumpPage(tester);

    await tester.tap(find.text('Edit Information'));
    await tester.pumpAndSettle();

    final emailField = find.widgetWithText(TextFormField, 'Email Address');

    await tester.enterText(emailField, 'existing@example.com');

    await tester.pump();

    final saveFinder = find.widgetWithText(FilledButton, 'Save Changes');

    await tester.ensureVisible(saveFinder);
    await tester.pumpAndSettle();

    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    expect(repository.updateCalls, 1);

    expect(find.text('This email address is already in use.'), findsOneWidget);

    await tester.enterText(emailField, 'available@example.com');

    await tester.pumpAndSettle();

    final updatedEmailField = tester.widget<TextFormField>(emailField);

    expect(updatedEmailField.controller?.text, 'available@example.com');

    final inputDecoration = tester.widget<InputDecorator>(
      find.descendant(of: emailField, matching: find.byType(InputDecorator)),
    );

    expect(
      inputDecoration.decoration.errorText,
      isNull,
      reason: 'The conflict must disappear after changing the rejected email.',
    );

    expect(find.text('This email address is already in use.'), findsNothing);

    expect(repository.updateCalls, 1);
  });
}
