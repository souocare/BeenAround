import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/sessions/domain/auth_session.dart';
import 'package:beenaround/features/sessions/domain/sessions_repository.dart';
import 'package:beenaround/features/sessions/presentation/navigation/open_active_sessions.dart';
import 'package:beenaround/features/sessions/presentation/pages/active_sessions_page.dart';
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
  username: 'otheruser',
  displayName: 'Other User',
  isAdmin: false,
);

final currentSession = AuthSession(
  id: 'current-session',
  type: AuthSessionType.mobile,
  createdAt: DateTime.utc(2026, 11, 20),
  lastUsedAt: DateTime.utc(2026, 11, 25),
  expiresAt: DateTime.utc(2026, 12, 20),
  isCurrent: true,
);

final otherSession = AuthSession(
  id: 'other-session',
  type: AuthSessionType.web,
  createdAt: DateTime.utc(2026, 11, 21),
  lastUsedAt: null,
  expiresAt: DateTime.utc(2026, 12, 21),
  isCurrent: false,
);

class FakeSessionsRepository implements SessionsRepository {
  Future<List<AuthSession>> Function()? onGet;
  int getCalls = 0;
  int revokeCalls = 0;
  int revokeAllCalls = 0;

  @override
  Future<List<AuthSession>> getSessions() {
    getCalls++;
    return onGet?.call() ?? Future.value([currentSession, otherSession]);
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    revokeCalls++;
  }

  @override
  Future<void> revokeAllOtherSessions() async {
    revokeAllCalls++;
  }
}

class FakeAuthSessionRepository implements SessionRepository {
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

/// Bounds the wait: if a route or auth state gets stuck, report a test
/// failure instead of awaiting a stream event that may never arrive.
Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  String reason = 'condition not reached',
}) async {
  for (var attempt = 0; attempt < 40 && !condition(); attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue, reason: reason);
  await tester.pump();
}

void main() {
  late AuthCubit authCubit;
  late FakeSessionsRepository repository;

  setUp(() async {
    repository = FakeSessionsRepository();
    authCubit = AuthCubit(
      sessionRepository: FakeAuthSessionRepository(),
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
      RepositoryProvider<SessionsRepository>.value(
        value: repository,
        child: BlocProvider.value(
          value: authCubit,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) {
                  return Center(
                    child: FilledButton(
                      onPressed: () => openActiveSessions(context),
                      child: const Text('Open Active Sessions'),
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
    await tester.tap(find.text('Open Active Sessions'));
    await tester.pumpAndSettle();
  }

  Future<void> openIndividualDialog(WidgetTester tester) async {
    final revokeButton = find.text('Revoke Session');
    await Scrollable.ensureVisible(
      tester.element(revokeButton),
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
    );
    await tester.pumpAndSettle();
    await tester.tap(revokeButton);
    await tester.pumpAndSettle();
    expect(find.text('Revoke Session?'), findsOneWidget);
  }

  Future<void> openBulkDialog(WidgetTester tester) async {
    final button = find.text('Sign Out Other Sessions');

    await tester.scrollUntilVisible(
      button,
      150,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.pumpAndSettle();

    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Sign Out Other Sessions?'), findsOneWidget);
  }

  testWidgets('opens Active Sessions when authenticated', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    expect(find.byType(ActiveSessionsPage), findsOneWidget);
    expect(find.text('Your sessions'), findsOneWidget);
    expect(find.text('Mobile App'), findsOneWidget);
    expect(find.text('Web Browser'), findsOneWidget);
    expect(repository.getCalls, 1);
  });

  testWidgets('does not open without authentication', (tester) async {
    await authCubit.close();
    authCubit = AuthCubit(
      sessionRepository: FakeAuthSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );
    await pumpNavigationHost(tester);
    await tester.tap(find.text('Open Active Sessions'));
    await tester.pump();
    expect(find.byType(ActiveSessionsPage), findsNothing);
    expect(repository.getCalls, 0);
  });

  testWidgets('closes Active Sessions when user changes', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    expect(find.byType(ActiveSessionsPage), findsOneWidget);
    await authCubit.acceptLogin(const LoginResult(user: secondUser));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionsPage), findsNothing);
  });

  testWidgets('closes when same user starts a new session', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    await authCubit.acceptLogin(const LoginResult(user: testUser));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionsPage), findsNothing);
  });

  testWidgets('discards pending session data after account switch', (
    tester,
  ) async {
    final pending = Completer<List<AuthSession>>();
    repository.onGet = () => pending.future;
    await pumpNavigationHost(tester);
    await tester.tap(find.text('Open Active Sessions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ActiveSessionsPage), findsOneWidget);
    expect(repository.getCalls, 1);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionsPage), findsNothing);
    pending.complete([currentSession, otherSession]);
    await tester.pumpAndSettle();
    expect(find.byType(ActiveSessionsPage), findsNothing);
    expect(find.text('Mobile App'), findsNothing);
    expect(find.text('Web Browser'), findsNothing);
  });

  testWidgets('closes Active Sessions on logout', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);

    expect(find.byType(ActiveSessionsPage), findsOneWidget);

    await tester.runAsync(() async {
      await authCubit.logout().timeout(const Duration(seconds: 5));
    });

    await tester.pumpAndSettle();

    expect(authCubit.state.isAuthenticated, isFalse);
    expect(find.byType(ActiveSessionsPage), findsNothing);
  });

  testWidgets('closes revocation dialog when authenticated user changes', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    await openIndividualDialog(tester);
    await authCubit.acceptLogin(const LoginResult(user: secondUser));
    await pumpUntil(
      tester,
      () =>
          find.byType(ActiveSessionsPage).evaluate().isEmpty &&
          find.text('Revoke Session?').evaluate().isEmpty,
      reason: 'dialog or page survived account switch',
    );
    expect(repository.revokeCalls, 0);
    expect(repository.revokeAllCalls, 0);
  });

  testWidgets('closes revocation dialog when same user starts a new session', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    await openIndividualDialog(tester);
    await authCubit.acceptLogin(const LoginResult(user: testUser));
    await pumpUntil(
      tester,
      () =>
          find.byType(ActiveSessionsPage).evaluate().isEmpty &&
          find.text('Revoke Session?').evaluate().isEmpty,
      reason: 'dialog survived new session for same user',
    );
    expect(repository.revokeCalls, 0);
  });

  testWidgets('closes revocation dialog on logout', (tester) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    await openIndividualDialog(tester);

    expect(find.text('Revoke Session?'), findsOneWidget);

    await tester.runAsync(() async {
      await authCubit.logout().timeout(const Duration(seconds: 5));
    });

    await tester.pumpAndSettle();

    expect(authCubit.state.isAuthenticated, isFalse);

    expect(find.byType(ActiveSessionsPage), findsNothing);
    expect(find.text('Revoke Session?'), findsNothing);

    expect(repository.revokeCalls, 0);
    expect(repository.revokeAllCalls, 0);
  });

  testWidgets('closes revoke-all dialog when authentication changes', (
    tester,
  ) async {
    await pumpNavigationHost(tester);
    await openPage(tester);
    await openBulkDialog(tester);
    await authCubit.acceptLogin(const LoginResult(user: secondUser));
    await pumpUntil(
      tester,
      () =>
          find.byType(ActiveSessionsPage).evaluate().isEmpty &&
          find.text('Sign Out Other Sessions?').evaluate().isEmpty,
      reason: 'bulk dialog or page survived account switch',
    );
    expect(repository.revokeAllCalls, 0);
  });
}
