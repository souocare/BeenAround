import 'package:beenaround/features/account/domain/account.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:beenaround/features/account/presentation/navigation/open_change_password.dart';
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
  @override
  Future<Account> getAccount() {
    throw UnimplementedError();
  }

  @override
  Future<Account> updateAccount(AccountUpdate update) {
    throw UnimplementedError();
  }

  @override
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {}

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
  late AuthCubit authCubit;

  setUp(() async {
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
      RepositoryProvider<AccountRepository>(
        create: (_) => FakeAccountRepository(),
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () => openChangePassword(context),
                      child: const Text('Open Change Password'),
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

  testWidgets('opens Change Password when authenticated', (tester) async {
    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsOneWidget);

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

  testWidgets('does not open without authentication', (tester) async {
    await authCubit.close();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);
  });

  testWidgets('closes Change Password when session changes', (tester) async {
    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsOneWidget);

    await authCubit.acceptLogin(
      const LoginResult(
        user: AuthenticatedUser(
          id: 'user-2',
          username: 'otheruser',
          displayName: 'Other User',
          isAdmin: false,
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);
  });

  testWidgets('closes old route when same user logs in again', (tester) async {
    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);
  });

  testWidgets('does not preserve passwords across sessions', (tester) async {
    await pumpNavigationHost(tester);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Current Password'),
      'old-password-123',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'New Password'),
      'new-password-456',
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Confirm New Password'),
      'new-password-456',
    );

    await tester.pump();

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await tester.pumpAndSettle();

    expect(find.byType(ChangePasswordPage), findsNothing);

    await tester.tap(find.text('Open Change Password'));
    await tester.pumpAndSettle();

    for (final field in tester.widgetList<TextFormField>(
      find.byType(TextFormField),
    )) {
      expect(field.controller?.text, isEmpty);
    }
  });
}
