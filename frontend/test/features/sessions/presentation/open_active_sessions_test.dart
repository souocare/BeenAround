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

  @override
  Future<List<AuthSession>> getSessions() {
    getCalls++;

    return onGet?.call() ?? Future.value([currentSession, otherSession]);
  }

  @override
  Future<void> revokeSession(String sessionId) async {}

  @override
  Future<void> revokeAllOtherSessions() async {}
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

    await openPage(tester);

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

    expect(find.byType(ActiveSessionsPage), findsOneWidget);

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

    // Start the route transition.
    await tester.pump();

    // Allow the MaterialPageRoute transition to complete.
    // Do not use pumpAndSettle while loading is pending.
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ActiveSessionsPage), findsOneWidget);
    expect(repository.getCalls, 1);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await tester.pumpAndSettle();

    expect(find.byType(ActiveSessionsPage), findsNothing);

    // Complete the old request after the route has been removed.
    pending.complete([currentSession, otherSession]);

    await tester.pumpAndSettle();

    // The old route and its session information must not reappear.
    expect(find.byType(ActiveSessionsPage), findsNothing);
    expect(find.text('Mobile App'), findsNothing);
    expect(find.text('Web Browser'), findsNothing);
  });

  testWidgets('closes Active Sessions on logout', (tester) async {
    await pumpNavigationHost(tester);

    await openPage(tester);

    expect(find.byType(ActiveSessionsPage), findsOneWidget);

    // Run the authentication operation using the real async event loop.
    await tester.runAsync(() async {
      await authCubit.logout();
    });

    // Process the authentication state change and route removal.
    await tester.pumpAndSettle();

    expect(find.byType(ActiveSessionsPage), findsNothing);
  });
}
