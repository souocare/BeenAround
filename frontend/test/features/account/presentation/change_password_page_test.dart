import 'dart:async';

import 'package:beenaround/features/account/application/change_password_cubit.dart';
import 'package:beenaround/features/account/domain/account.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:beenaround/features/account/presentation/pages/change_password_page.dart';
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

class FakeAccountRepository implements AccountRepository {
  Future<void> Function({
    required String currentPassword,
    required String newPassword,
  })?
  onChangePassword;

  int changePasswordCalls = 0;

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) {
    changePasswordCalls++;

    final handler = onChangePassword;

    if (handler == null) {
      throw UnimplementedError('Change password handler not configured.');
    }

    return handler(currentPassword: currentPassword, newPassword: newPassword);
  }

  @override
  Future<Account> getAccount() {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteAccount({required String currentPassword}) async {
    throw UnimplementedError();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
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
  late ChangePasswordCubit passwordCubit;

  setUp(() async {
    repository = FakeAccountRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    passwordCubit = ChangePasswordCubit(
      repository: repository,
      authCubit: authCubit,
    );
  });

  tearDown(() async {
    await passwordCubit.close();
    await authCubit.close();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: passwordCubit,
          child: const ChangePasswordPage(),
        ),
      ),
    );
  }

  Future<void> enterPasswords(
    WidgetTester tester, {
    String currentPassword = 'old-password-123',
    String newPassword = 'new-password-456',
    String confirmation = 'new-password-456',
  }) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Current Password'),
      currentPassword,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'New Password'),
      newPassword,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm New Password'),
      confirmation,
    );

    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.widgetWithText(FilledButton, 'Change Password');

    await tester.ensureVisible(button);
    await tester.pump();

    await tester.tap(button);
    await tester.pump();
  }

  bool isPasswordObscured(WidgetTester tester, Finder fieldFinder) {
    final editableText = tester.widget<EditableText>(
      find.descendant(of: fieldFinder, matching: find.byType(EditableText)),
    );

    return editableText.obscureText;
  }

  testWidgets('shows three password fields', (tester) async {
    await pumpPage(tester);

    expect(find.text('Change Password'), findsWidgets);

    expect(find.byType(TextFormField), findsNWidgets(3));

    expect(
      find.widgetWithText(TextFormField, 'Current Password'),
      findsOneWidget,
    );

    expect(find.widgetWithText(TextFormField, 'New Password'), findsOneWidget);

    expect(
      find.widgetWithText(TextFormField, 'Confirm New Password'),
      findsOneWidget,
    );
  });

  testWidgets('passwords are hidden by default', (tester) async {
    await pumpPage(tester);

    final fields = find.byType(TextFormField);

    expect(fields, findsNWidgets(3));

    for (final field in fields.evaluate()) {
      final editableText = tester.widget<EditableText>(
        find.descendant(
          of: find.byWidget(field.widget),
          matching: find.byType(EditableText),
        ),
      );

      expect(editableText.obscureText, isTrue);
    }
  });

  testWidgets('visibility button toggles password display', (tester) async {
    await pumpPage(tester);

    final currentPasswordField = find.widgetWithText(
      TextFormField,
      'Current Password',
    );

    expect(isPasswordObscured(tester, currentPasswordField), isTrue);

    await tester.tap(find.byTooltip('Show current password'));

    await tester.pump();

    expect(isPasswordObscured(tester, currentPasswordField), isFalse);

    await tester.tap(find.byTooltip('Hide current password'));

    await tester.pump();

    expect(isPasswordObscured(tester, currentPasswordField), isTrue);
  });

  testWidgets('rejects empty password fields', (tester) async {
    await pumpPage(tester);

    await submit(tester);

    expect(find.text('Enter your current password.'), findsOneWidget);

    expect(find.text('Enter a new password.'), findsOneWidget);

    expect(find.text('Confirm your new password.'), findsOneWidget);

    expect(repository.changePasswordCalls, 0);
  });

  testWidgets('rejects passwords shorter than 12 characters', (tester) async {
    await pumpPage(tester);

    await enterPasswords(tester, newPassword: 'short', confirmation: 'short');

    await submit(tester);

    expect(
      find.text('Password must contain at least 12 characters.'),
      findsOneWidget,
    );

    expect(repository.changePasswordCalls, 0);
  });

  testWidgets('rejects mismatched confirmation', (tester) async {
    await pumpPage(tester);

    await enterPasswords(tester, confirmation: 'different-password-789');

    await submit(tester);

    expect(find.text('Passwords do not match.'), findsOneWidget);

    expect(repository.changePasswordCalls, 0);
  });

  testWidgets('submits valid passwords exactly as entered', (tester) async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          expect(currentPassword, ' old-password-123 ');
          expect(newPassword, ' new-password-456 ');
        };

    await pumpPage(tester);

    await enterPasswords(
      tester,
      currentPassword: ' old-password-123 ',
      newPassword: ' new-password-456 ',
      confirmation: ' new-password-456 ',
    );

    await submit(tester);

    await tester.pump();

    expect(repository.changePasswordCalls, 1);

    expect(find.text('Password updated'), findsOneWidget);

    expect(
      find.text('Your password has been changed successfully.'),
      findsOneWidget,
    );

    expect(
      find.textContaining('Your other active sessions have been signed out'),
      findsOneWidget,
    );

    expect(find.widgetWithText(FilledButton, 'Done'), findsOneWidget);
  });

  testWidgets('removes password fields after success', (tester) async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {};

    await pumpPage(tester);

    await enterPasswords(tester);

    await submit(tester);

    await tester.pump();

    expect(repository.changePasswordCalls, 1);

    expect(find.text('Password updated'), findsOneWidget);

    expect(find.byType(TextFormField), findsNothing);

    expect(find.widgetWithText(FilledButton, 'Change Password'), findsNothing);

    expect(find.widgetWithText(FilledButton, 'Done'), findsOneWidget);
  });

  testWidgets('shows incorrect current password error', (tester) async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {
          throw const AccountException(AccountFailure.incorrectPassword);
        };

    await pumpPage(tester);

    await enterPasswords(tester);

    await submit(tester);

    await tester.pump();

    expect(find.text('Your current password is incorrect.'), findsOneWidget);

    expect(repository.changePasswordCalls, 1);
  });

  testWidgets('disables submission while request is pending', (tester) async {
    final pending = Completer<void>();

    repository.onChangePassword =
        ({required currentPassword, required newPassword}) {
          return pending.future;
        };

    await pumpPage(tester);

    await enterPasswords(tester);

    await submit(tester);

    expect(repository.changePasswordCalls, 1);

    final submittingButton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Updating Password...'),
    );

    expect(submittingButton.onPressed, isNull);

    for (final field in tester.widgetList<TextFormField>(
      find.byType(TextFormField),
    )) {
      expect(field.enabled, isFalse);
    }

    pending.complete();

    await tester.pump();
    await tester.pump();

    expect(repository.changePasswordCalls, 1);
  });

  testWidgets('clears credentials when password state resets', (tester) async {
    await pumpPage(tester);
    await enterPasswords(tester);

    final previousGeneration = authCubit.sessionGeneration;
    final previousRevision = passwordCubit.state.resetRevision;

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    expect(authCubit.sessionGeneration, greaterThan(previousGeneration));

    // The Cubit must observe the new authentication session.
    await tester.pump();

    expect(passwordCubit.state.resetRevision, greaterThan(previousRevision));

    // Flush the asynchronous BlocListener notification.
    // The controllers must be inspected only after the listener runs.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });

    await tester.pump();

    for (final field in tester.widgetList<TextFormField>(
      find.byType(TextFormField),
    )) {
      expect(
        field.controller?.text,
        isEmpty,
        reason: 'Credentials must be cleared after a session change.',
      );
    }

    expect(repository.changePasswordCalls, 0);
  });
  testWidgets('Done returns to the previous page', (tester) async {
    repository.onChangePassword =
        ({required currentPassword, required newPassword}) async {};

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return FilledButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => BlocProvider.value(
                        value: passwordCubit,
                        child: const ChangePasswordPage(),
                      ),
                    ),
                  );
                },
                child: const Text('Open Security'),
              );
            },
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Security'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsOneWidget);

    await enterPasswords(tester);
    await submit(tester);

    await tester.pump();

    expect(find.text('Password updated'), findsOneWidget);

    final doneButton = find.widgetWithText(FilledButton, 'Done');

    await tester.ensureVisible(doneButton);
    await tester.pump();

    await tester.tap(doneButton);
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);

    expect(find.text('Open Security'), findsOneWidget);
  });
}
