import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/sessions/application/sessions_cubit.dart';
import 'package:beenaround/features/sessions/application/sessions_state.dart';
import 'package:beenaround/features/sessions/domain/auth_session.dart';
import 'package:beenaround/features/sessions/domain/sessions_failure.dart';
import 'package:beenaround/features/sessions/domain/sessions_repository.dart';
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

final currentSession = AuthSession(
  id: 'current-session',
  type: AuthSessionType.web,
  createdAt: DateTime.utc(2026, 11, 20),
  lastUsedAt: DateTime.utc(2026, 11, 25),
  expiresAt: DateTime.utc(2026, 12, 20),
  isCurrent: true,
);

final otherSession = AuthSession(
  id: 'other-session',
  type: AuthSessionType.mobile,
  createdAt: DateTime.utc(2026, 11, 21),
  lastUsedAt: DateTime.utc(2026, 11, 24),
  expiresAt: DateTime.utc(2026, 12, 21),
  isCurrent: false,
);

class FakeSessionsRepository implements SessionsRepository {
  int getCalls = 0;
  int revokeCalls = 0;
  int revokeAllCalls = 0;

  Future<void> Function(String sessionId)? onRevoke;
  Future<void> Function()? onRevokeAll;

  @override
  Future<List<AuthSession>> getSessions() async {
    getCalls++;
    return [currentSession, otherSession];
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    revokeCalls++;
    if (onRevoke != null) await onRevoke!(sessionId);
  }

  @override
  Future<void> revokeAllOtherSessions() async {
    revokeAllCalls++;
    if (onRevokeAll != null) await onRevokeAll!();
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

/// Pumps bounded frames until [condition] is true. Unlike listening to a
/// stream after the fact, this cannot miss an already-emitted Cubit state.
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
  late FakeSessionsRepository repository;
  late AuthCubit authCubit;
  late SessionsCubit sessionsCubit;

  setUp(() async {
    repository = FakeSessionsRepository();
    authCubit = AuthCubit(
      sessionRepository: FakeAuthSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );
    await authCubit.acceptLogin(const LoginResult(user: testUser));
    sessionsCubit = SessionsCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await sessionsCubit.close();
    await authCubit.close();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      BlocProvider.value(
        value: authCubit,
        child: BlocProvider.value(
          value: sessionsCubit,
          child: const MaterialApp(home: ActiveSessionsPage()),
        ),
      ),
    );
    await sessionsCubit.loadSessions();
    await tester.pumpAndSettle();
  }

  Future<void> confirmIndividual(WidgetTester tester) async {
    await tester.tap(find.text('Revoke Session'));
    await tester.pumpAndSettle();
    expect(find.text('Revoke Session?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Revoke Session'));
    await tester.pump();
  }

  Future<void> confirmAll(WidgetTester tester) async {
    await tester.tap(find.text('Sign Out Other Sessions'));
    await tester.pumpAndSettle();
    expect(find.text('Sign Out Other Sessions?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign Out Others'));
    await tester.pump();
  }

  testWidgets('current session cannot be revoked', (tester) async {
    await pumpPage(tester);
    expect(find.text('This session'), findsOneWidget);
    expect(find.text('Revoke Session'), findsOneWidget);
    expect(repository.revokeCalls, 0);
  });

  testWidgets('cancelling individual revocation does not call API', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.tap(find.text('Revoke Session'));
    await tester.pumpAndSettle();
    expect(find.text('Revoke Session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.revokeCalls, 0);
    expect(find.text('Mobile App'), findsOneWidget);
  });

  testWidgets('confirming individual revocation removes session', (
    tester,
  ) async {
    await pumpPage(tester);
    await confirmIndividual(tester);

    await pumpUntil(
      tester,
      () =>
          sessionsCubit.state.actionSuccess ==
          SessionActionSuccess.revokedSession,
      reason: 'individual revocation did not complete',
    );
    expect(repository.revokeCalls, 1);
    expect(sessionsCubit.state.sessions, hasLength(1));
    expect(sessionsCubit.state.sessions.single.id, currentSession.id);
    expect(find.text('No other active sessions.'), findsOneWidget);
    expect(find.text('Session revoked successfully.'), findsOneWidget);
  });

  testWidgets('failed revocation preserves sessions and shows error', (
    tester,
  ) async {
    repository.onRevoke = (_) async {
      throw const SessionsException(SessionsFailure.unavailable);
    };
    await pumpPage(tester);
    await confirmIndividual(tester);

    await pumpUntil(
      tester,
      () => sessionsCubit.state.actionFailure == SessionsFailure.unavailable,
      reason: 'revocation failure was not emitted',
    );
    expect(repository.revokeCalls, 1);
    expect(sessionsCubit.state.actionSuccess, isNull);
    expect(sessionsCubit.state.sessions, hasLength(2));
    expect(find.text('Mobile App'), findsOneWidget);
    expect(
      find.text('Unable to connect to the server. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('cancelling revoke all does not call API', (tester) async {
    await pumpPage(tester);
    await tester.tap(find.text('Sign Out Other Sessions'));
    await tester.pumpAndSettle();
    expect(find.text('Sign Out Other Sessions?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.revokeAllCalls, 0);
    expect(sessionsCubit.state.sessions, hasLength(2));
  });

  testWidgets('confirming revoke all preserves current session', (
    tester,
  ) async {
    await pumpPage(tester);
    await confirmAll(tester);

    await pumpUntil(
      tester,
      () =>
          sessionsCubit.state.actionSuccess ==
          SessionActionSuccess.revokedOthers,
      reason: 'bulk revocation did not complete',
    );
    expect(repository.revokeAllCalls, 1);
    expect(sessionsCubit.state.sessions, hasLength(1));
    expect(sessionsCubit.state.sessions.single.id, currentSession.id);
    expect(find.text('No other active sessions.'), findsOneWidget);
    expect(
      find.text('Other sessions signed out successfully.'),
      findsOneWidget,
    );
  });

  testWidgets('disables other actions during revocation', (tester) async {
    final pending = Completer<void>();
    repository.onRevoke = (_) => pending.future;
    await pumpPage(tester);
    await confirmIndividual(tester);

    // Wait for the operation to start, NOT for its success:
    // success cannot occur until [pending] is completed.
    await pumpUntil(
      tester,
      () =>
          repository.revokeCalls == 1 &&
          sessionsCubit.state.revokingSessionId == otherSession.id,
      reason: 'pending revocation did not start',
    );

    final revokeAllButton = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Sign Out Other Sessions'),
    );
    expect(revokeAllButton.onPressed, isNull);
    expect(repository.revokeAllCalls, 0);

    pending.complete();
    await pumpUntil(
      tester,
      () =>
          sessionsCubit.state.actionSuccess ==
          SessionActionSuccess.revokedSession,
      reason: 'pending revocation did not finish',
    );
    expect(repository.revokeAllCalls, 0);
  });
}
