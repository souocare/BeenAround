import 'dart:async';

import 'package:beenaround/features/administration/application/user_management_cubit.dart';
import 'package:beenaround/features/administration/application/user_management_state.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/administration/presentation/pages/user_management_page.dart';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

// -----------------------------------------------------------------------------
// Test users
// -----------------------------------------------------------------------------

const authenticatedAdmin = AuthenticatedUser(
  id: 'admin-1',
  username: 'admin',
  displayName: 'Administrator',
  isAdmin: true,
);

const authenticatedRegularUser = AuthenticatedUser(
  id: 'regular-1',
  username: 'regularuser',
  displayName: 'Regular User',
  isAdmin: false,
);

final johnDoe = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440001',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 26),
);

final aliceSmith = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440002',
  username: 'alice',
  email: 'alice@example.com',
  displayName: 'Alice Smith',
  isActive: false,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 25),
);

final serverAdmin = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440003',
  username: 'serveradmin',
  email: 'admin@example.com',
  displayName: 'Server Administrator',
  isActive: true,
  isAdmin: true,
  createdAt: DateTime.utc(2026, 11, 24),
);

// -----------------------------------------------------------------------------
// Page helpers
// -----------------------------------------------------------------------------

AdminUsersPage makePage({
  List<AdminUser>? users,
  int? total,
  int limit = 25,
  int offset = 0,
}) {
  final items = users ?? [johnDoe];

  return AdminUsersPage(
    items: items,
    total: total ?? items.length,
    limit: limit,
    offset: offset,
  );
}

// -----------------------------------------------------------------------------
// Repository request recording
// -----------------------------------------------------------------------------

class RecordedUsersRequest {
  const RecordedUsersRequest({
    required this.search,
    required this.isActive,
    required this.isAdmin,
    required this.limit,
    required this.offset,
  });

  final String? search;
  final bool? isActive;
  final bool? isAdmin;
  final int limit;
  final int offset;
}

class FakeUserManagementRepository implements UserManagementRepository {
  Future<AdminUsersPage> Function(RecordedUsersRequest request)? onGet;

  final List<RecordedUsersRequest> requests = [];

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) {
    final request = RecordedUsersRequest(
      search: search,
      isActive: isActive,
      isAdmin: isAdmin,
      limit: limit,
      offset: offset,
    );

    requests.add(request);

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError(
        'FakeUserManagementRepository.onGet is not configured.',
      );
    }

    return handler(request);
  }

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) {
    throw UnimplementedError(
      'Account creation is not supported by this test fake.',
    );
  }
}

// -----------------------------------------------------------------------------
// Authentication fake
// -----------------------------------------------------------------------------

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return authenticatedAdmin;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

// -----------------------------------------------------------------------------
// Test harness
// -----------------------------------------------------------------------------

class UserManagementTestHarness {
  UserManagementTestHarness({
    required this.repository,
    required this.authCubit,
    required this.cubit,
  });

  final FakeUserManagementRepository repository;
  final AuthCubit authCubit;
  final UserManagementCubit cubit;

  Future<void> dispose() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  }
}

Future<UserManagementTestHarness> createHarness({
  required FakeUserManagementRepository repository,
  AuthenticatedUser user = authenticatedAdmin,
}) async {
  final authCubit = AuthCubit(
    sessionRepository: FakeSessionRepository(),
    tokenStorage: null,
    isWeb: true,
  );

  await authCubit.acceptLogin(LoginResult(user: user));

  final cubit = UserManagementCubit(
    repository: repository,
    authCubit: authCubit,
  );

  return UserManagementTestHarness(
    repository: repository,
    authCubit: authCubit,
    cubit: cubit,
  );
}

Future<void> pumpUserManagementPage(
  WidgetTester tester,
  UserManagementTestHarness harness,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
      home: BlocProvider<UserManagementCubit>.value(
        value: harness.cubit,
        child: const UserManagementPage(),
      ),
    ),
  );
}

/// Gives the administrative page enough room for its desktop-width layout.
///
/// This keeps widget tests focused on behaviour instead of incidental
/// scrolling caused by the default test viewport.
Future<void> configureTestViewport(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(900, 1100));

  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
  });
}

// -----------------------------------------------------------------------------
// Tests
// -----------------------------------------------------------------------------

void main() {
  group('UserManagementPage', () {
    // -------------------------------------------------------------------------
    // 1. Initial loading
    // -------------------------------------------------------------------------

    testWidgets('shows a loading indicator while fetching users', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      final pending = Completer<AdminUsersPage>();

      repository.onGet = (_) => pending.future;

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      final loading = harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('User Management'), findsOneWidget);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      expect(find.text('John Doe'), findsNothing);

      pending.complete(makePage());

      await loading;

      await tester.pump();

      expect(find.text('John Doe'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // 2. Account rendering
    // -------------------------------------------------------------------------

    testWidgets('renders registered users and account information', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [johnDoe, aliceSmith, serverAdmin], total: 3);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('User Management'), findsOneWidget);

      expect(find.text('Manage registered users'), findsOneWidget);

      expect(find.text('3 matching accounts'), findsOneWidget);

      expect(find.text('John Doe'), findsOneWidget);

      expect(find.text('@johndoe'), findsOneWidget);

      expect(find.text('Alice Smith'), findsOneWidget);

      expect(find.text('@alice'), findsOneWidget);

      expect(find.text('Server Administrator'), findsOneWidget);

      expect(find.text('@serveradmin'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // 3. Account roles and status
    // -------------------------------------------------------------------------

    testWidgets('shows administrator and inactive account labels', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [aliceSmith, serverAdmin]);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('Inactive'), findsOneWidget);

      expect(find.text('Administrator'), findsOneWidget);

      expect(find.text('User'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // 4. Empty results
    // -------------------------------------------------------------------------

    testWidgets('shows empty state when no accounts are returned', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [], total: 0);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('No users found'), findsOneWidget);

      expect(find.text('John Doe'), findsNothing);
    });

    testWidgets('shows filtered empty state', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [], total: 0);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.setSearch('nonexistent');

      await pumpUserManagementPage(tester, harness);

      expect(find.text('No matching users'), findsOneWidget);

      expect(
        find.text('Try adjusting your search or filters.'),
        findsOneWidget,
      );
    });

    // -------------------------------------------------------------------------
    // 5. Search debounce
    // -------------------------------------------------------------------------

    testWidgets('search waits for debounce before requesting users', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async => makePage();

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await pumpUserManagementPage(tester, harness);

      expect(repository.requests, isEmpty);

      await tester.enterText(find.byType(TextField), 'john');

      // Less than the 350 ms debounce interval.
      await tester.pump(const Duration(milliseconds: 349));

      expect(repository.requests, isEmpty);

      // Complete the debounce interval.
      await tester.pump(const Duration(milliseconds: 1));

      await tester.pumpAndSettle();

      expect(repository.requests, hasLength(1));

      expect(repository.requests.single.search, 'john');

      expect(repository.requests.single.offset, 0);

      expect(harness.cubit.state.search, 'john');
    });

    testWidgets('rapid typing triggers only the latest search', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async => makePage();

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await pumpUserManagementPage(tester, harness);

      await tester.enterText(find.byType(TextField), 'jo');

      await tester.pump(const Duration(milliseconds: 200));

      await tester.enterText(find.byType(TextField), 'john');

      await tester.pump(const Duration(milliseconds: 350));

      await tester.pumpAndSettle();

      expect(repository.requests, hasLength(1));

      expect(repository.requests.single.search, 'john');
    });

    // -------------------------------------------------------------------------
    // 6. Clearing search
    // -------------------------------------------------------------------------

    testWidgets('clear search requests unfiltered results', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async => makePage();

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.setSearch('john');

      await pumpUserManagementPage(tester, harness);

      expect(harness.cubit.state.search, 'john');

      await tester.tap(find.byTooltip('Clear search'));

      await tester.pumpAndSettle();

      expect(harness.cubit.state.search, isEmpty);

      expect(repository.requests.last.search, isNull);
    });

    // -------------------------------------------------------------------------
    // 7. Active status filter
    // -------------------------------------------------------------------------

    testWidgets('status filter supports inactive accounts', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [aliceSmith]);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      await tester.tap(find.byKey(const ValueKey('active-null')));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Inactive').last);

      await tester.pumpAndSettle();

      expect(repository.requests.last.isActive, isFalse);

      expect(harness.cubit.state.isActiveFilter, isFalse);

      expect(repository.requests.last.offset, 0);
    });

    // -------------------------------------------------------------------------
    // 8. Administrator filter
    // -------------------------------------------------------------------------

    testWidgets('role filter supports administrators', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [serverAdmin]);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      await tester.tap(find.byKey(const ValueKey('admin-null')));

      await tester.pumpAndSettle();

      await tester.tap(find.text('Administrators').last);

      await tester.pumpAndSettle();

      expect(repository.requests.last.isAdmin, isTrue);

      expect(harness.cubit.state.isAdminFilter, isTrue);
    });

    // -------------------------------------------------------------------------
    // 9. Pagination
    // -------------------------------------------------------------------------

    testWidgets('next and previous buttons navigate between pages', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (request) async {
        return makePage(
          users: [johnDoe],
          total: 60,
          limit: request.limit,
          offset: request.offset,
        );
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('Showing 1–1 of 60'), findsOneWidget);

      await tester.ensureVisible(find.text('Next'));

      await tester.tap(find.text('Next'));

      await tester.pumpAndSettle();

      expect(repository.requests.last.offset, 25);

      expect(harness.cubit.state.offset, 25);

      expect(find.text('Showing 26–26 of 60'), findsOneWidget);

      await tester.ensureVisible(find.text('Previous'));

      await tester.tap(find.text('Previous'));

      await tester.pumpAndSettle();

      expect(repository.requests.last.offset, 0);

      expect(harness.cubit.state.offset, 0);
    });

    testWidgets('pagination disables unavailable actions', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [johnDoe], total: 1);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      final previousButton = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Previous'),
          matching: find.byType(OutlinedButton),
        ),
      );

      final nextButton = tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('Next'),
          matching: find.byType(OutlinedButton),
        ),
      );

      expect(previousButton.onPressed, isNull);

      expect(nextButton.onPressed, isNull);
    });

    // -------------------------------------------------------------------------
    // 10. Refresh
    // -------------------------------------------------------------------------

    testWidgets('refresh button reloads users', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      var total = 1;

      repository.onGet = (_) async {
        return makePage(total: total);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(repository.requests, hasLength(1));

      total = 2;

      await tester.tap(find.byTooltip('Refresh users'));

      await tester.pumpAndSettle();

      expect(repository.requests, hasLength(2));

      expect(harness.cubit.state.page?.total, 2);
    });

    // -------------------------------------------------------------------------
    // 11. Network failure and retry
    // -------------------------------------------------------------------------

    testWidgets('network failure shows retry action', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      var attempts = 0;

      repository.onGet = (_) async {
        attempts++;

        if (attempts == 1) {
          throw const AdministrationException(
            AdministrationFailure.unavailable,
          );
        }

        return makePage();
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('Unable to connect to the server.'), findsOneWidget);

      expect(find.text('Retry'), findsOneWidget);

      await tester.tap(find.text('Retry'));

      await tester.pumpAndSettle();

      expect(attempts, 2);

      expect(harness.cubit.state.phase, UserManagementPhase.ready);

      expect(find.text('John Doe'), findsOneWidget);
    });

    // -------------------------------------------------------------------------
    // 12. Unauthorized
    // -------------------------------------------------------------------------

    testWidgets('401 shows access denied without exposing accounts', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(
        find.text(
          'Your session is no longer authorized to access user management.',
        ),
        findsOneWidget,
      );

      expect(find.text('John Doe'), findsNothing);

      final refreshButton = tester.widget<IconButton>(
        find.ancestor(
          of: find.byTooltip('Refresh users'),
          matching: find.byType(IconButton),
        ),
      );

      expect(refreshButton.onPressed, isNull);
    });

    // -------------------------------------------------------------------------
    // 13. Forbidden
    // -------------------------------------------------------------------------

    testWidgets('403 shows insufficient permissions', (tester) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(
        find.text('You no longer have permission to manage users.'),
        findsOneWidget,
      );

      expect(find.text('John Doe'), findsNothing);
    });

    // -------------------------------------------------------------------------
    // 14. Regular user
    // -------------------------------------------------------------------------

    testWidgets('regular user cannot load administrative accounts', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async => makePage();

      final harness = await createHarness(
        repository: repository,
        user: authenticatedRegularUser,
      );

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(repository.requests, isEmpty);

      expect(find.text('John Doe'), findsNothing);
    });

    // -------------------------------------------------------------------------
    // 15. Session changes
    // -------------------------------------------------------------------------

    testWidgets('changing authentication clears displayed user data', (
      tester,
    ) async {
      await configureTestViewport(tester);

      final repository = FakeUserManagementRepository();

      repository.onGet = (_) async {
        return makePage(users: [johnDoe]);
      };

      final harness = await createHarness(repository: repository);

      addTearDown(harness.dispose);

      await harness.cubit.loadUsers();

      await pumpUserManagementPage(tester, harness);

      expect(find.text('John Doe'), findsOneWidget);

      await harness.authCubit.acceptLogin(
        const LoginResult(user: authenticatedRegularUser),
      );

      await tester.pump();

      expect(harness.cubit.state.page, isNull);

      expect(find.text('John Doe'), findsNothing);
    });
  });
}
