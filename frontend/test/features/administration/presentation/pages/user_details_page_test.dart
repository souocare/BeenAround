import 'dart:async';

import 'package:beenaround/features/administration/application/admin_user_actions_cubit.dart';

import 'package:beenaround/features/administration/domain/admin_session_revocation.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_actions_repository.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';

import 'package:beenaround/features/administration/presentation/pages/user_details_page.dart';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

const adminIdentity = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const regularIdentity = AuthenticatedUser(
  id: 'regular-1',
  username: 'regular',
  displayName: 'Regular User',
  isAdmin: false,
);

final selectedUser = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 27),
);

AdminUser makeUser({
  bool isActive = true,
  bool isAdmin = false,
  String? displayName,
}) {
  return AdminUser(
    id: selectedUser.id,
    username: selectedUser.username,
    email: selectedUser.email,
    displayName: displayName ?? selectedUser.displayName,
    isActive: isActive,
    isAdmin: isAdmin,
    createdAt: selectedUser.createdAt,
  );
}

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return adminIdentity;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

class FakeActionsRepository implements AdminUserActionsRepository {
  Future<AdminUser> Function(bool isActive)? onActive;
  Future<AdminUser> Function(bool isAdmin)? onAdmin;
  Future<void> Function(String password)? onReset;
  Future<AdminSessionRevocation> Function()? onRevoke;

  @override
  Future<AdminUser> setUserActive({
    required String userId,
    required bool isActive,
  }) {
    final handler = onActive;

    if (handler == null) {
      throw UnimplementedError();
    }

    return handler(isActive);
  }

  @override
  Future<AdminUser> setUserAdmin({
    required String userId,
    required bool isAdmin,
  }) {
    final handler = onAdmin;

    if (handler == null) {
      throw UnimplementedError();
    }

    return handler(isAdmin);
  }

  @override
  Future<void> resetUserPassword({
    required String userId,
    required String newPassword,
  }) {
    final handler = onReset;

    if (handler == null) {
      throw UnimplementedError();
    }

    return handler(newPassword);
  }

  @override
  Future<AdminSessionRevocation> revokeUserSessions({required String userId}) {
    final handler = onRevoke;

    if (handler == null) {
      throw UnimplementedError();
    }

    return handler();
  }
}

class TestHarness {
  const TestHarness({
    required this.authCubit,
    required this.actionsCubit,
    required this.repository,
  });

  final AuthCubit authCubit;
  final AdminUserActionsCubit actionsCubit;
  final FakeActionsRepository repository;

  Future<void> dispose() async {
    if (!actionsCubit.isClosed) {
      await actionsCubit.close();
    }

    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  }
}

Future<TestHarness> createHarness({
  AdminUser? user,
  AuthenticatedUser identity = adminIdentity,
}) async {
  final repository = FakeActionsRepository();

  final authCubit = AuthCubit(
    sessionRepository: FakeSessionRepository(),
    tokenStorage: null,
    isWeb: true,
  );

  await authCubit.acceptLogin(LoginResult(user: identity));

  final actionsCubit = AdminUserActionsCubit(
    user: user ?? selectedUser,
    repository: repository,
    authCubit: authCubit,
  );

  return TestHarness(
    authCubit: authCubit,
    actionsCubit: actionsCubit,
    repository: repository,
  );
}

Future<void> pumpDetails(WidgetTester tester, TestHarness harness) async {
  await tester.binding.setSurfaceSize(const Size(900, 1100));

  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
  });

  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      home: BlocProvider<AdminUserActionsCubit>.value(
        value: harness.actionsCubit,
        child: const UserDetailsPage(),
      ),
    ),
  );
}

void main() {
  group('UserDetailsPage', () {
    testWidgets('renders selected user identity', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('User Details'), findsOneWidget);
      expect(find.text('John Doe'), findsWidgets);
      expect(find.text('@johndoe'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Regular User'), findsOneWidget);
    });

    testWidgets('renders account information', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('ACCOUNT INFORMATION'), findsOneWidget);

      expect(find.text('Username'), findsOneWidget);
      expect(find.text('johndoe'), findsOneWidget);

      expect(find.text('Email'), findsOneWidget);
      expect(find.text('john@example.com'), findsOneWidget);

      expect(find.text('Display Name'), findsOneWidget);
      expect(find.text('27 Nov 2026'), findsOneWidget);
    });

    testWidgets('renders account status', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('ACCOUNT STATUS'), findsOneWidget);
      expect(find.text('Active Account'), findsOneWidget);
      expect(find.text('Administrator'), findsOneWidget);

      expect(find.text('Yes'), findsOneWidget);
      expect(find.text('No'), findsOneWidget);
    });

    testWidgets('renders inactive administrator account', (tester) async {
      final harness = await createHarness(
        user: makeUser(isActive: false, isAdmin: true),
      );

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('Administrator'), findsWidgets);

      expect(find.text('Regular User'), findsNothing);
    });

    testWidgets('updates account status after server-confirmed mutation', (
      tester,
    ) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onActive = (_) async {
        return makeUser(isActive: false);
      };

      await pumpDetails(tester, harness);

      expect(find.text('Active'), findsOneWidget);

      final updated = await harness.actionsCubit.setUserActive(false);

      expect(updated, isTrue);

      await tester.pump();

      expect(find.text('Inactive'), findsOneWidget);
      expect(find.text('Active'), findsNothing);

      expect(find.text('Account status updated successfully.'), findsOneWidget);
    });

    testWidgets('shows progress without changing account prematurely', (
      tester,
    ) async {
      final pending = Completer<AdminUser>();

      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onActive = (_) => pending.future;

      await pumpDetails(tester, harness);

      final operation = harness.actionsCubit.setUserActive(false);

      await tester.pump();

      expect(find.text('Updating account...'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('Inactive'), findsNothing);

      pending.complete(makeUser(isActive: false));

      expect(await operation, isTrue);

      await tester.pump();

      expect(find.text('Inactive'), findsOneWidget);
    });

    testWidgets('shows administrator privilege updates', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onAdmin = (_) async {
        return makeUser(isAdmin: true);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.setUserAdmin(true), isTrue);

      await tester.pump();

      expect(find.text('Administrator'), findsWidgets);

      expect(
        find.text('Administrator privileges updated successfully.'),
        findsOneWidget,
      );
    });

    testWidgets('shows session revocation count', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onRevoke = () async {
        return const AdminSessionRevocation(revokedCount: 3);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.revokeSessions(), isTrue);

      await tester.pump();

      expect(find.text('3 sessions revoked.'), findsOneWidget);
    });

    testWidgets('shows zero revoked sessions', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onRevoke = () async {
        return const AdminSessionRevocation(revokedCount: 0);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.revokeSessions(), isTrue);

      await tester.pump();

      expect(find.text('No sessions needed revocation.'), findsOneWidget);
    });

    testWidgets('shows network failures without changing account', (
      tester,
    ) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onActive = (_) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.setUserActive(false), isFalse);

      await tester.pump();

      expect(find.text('Active'), findsOneWidget);

      expect(
        find.textContaining('Unable to connect to the server.'),
        findsOneWidget,
      );
    });

    testWidgets('401 hides administrative account information', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onActive = (_) {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.setUserActive(false), isFalse);

      await tester.pump();

      expect(
        find.textContaining('Your session is no longer authorized'),
        findsOneWidget,
      );

      expect(find.text('John Doe'), findsNothing);
      expect(find.text('john@example.com'), findsNothing);
    });

    testWidgets('403 hides administrative account information', (tester) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      harness.repository.onAdmin = (_) {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      await pumpDetails(tester, harness);

      expect(await harness.actionsCubit.setUserAdmin(true), isFalse);

      await tester.pump();

      expect(
        find.textContaining('You no longer have permission'),
        findsOneWidget,
      );

      expect(find.text('John Doe'), findsNothing);
    });

    testWidgets('authentication change clears displayed user data', (
      tester,
    ) async {
      final harness = await createHarness();

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('John Doe'), findsWidgets);

      await harness.authCubit.acceptLogin(
        const LoginResult(user: regularIdentity),
      );

      await tester.pump();

      expect(find.text('John Doe'), findsNothing);

      expect(find.text('User information is unavailable.'), findsOneWidget);
    });

    testWidgets('renders unavailable state for regular authentication', (
      tester,
    ) async {
      final harness = await createHarness(identity: regularIdentity);

      addTearDown(harness.dispose);

      await pumpDetails(tester, harness);

      expect(find.text('User information is unavailable.'), findsOneWidget);

      expect(find.text('John Doe'), findsNothing);
    });
  });
}
