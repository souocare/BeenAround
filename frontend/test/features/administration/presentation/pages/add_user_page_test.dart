import 'dart:async';

import 'package:beenaround/features/administration/application/create_admin_user_cubit.dart';
import 'package:beenaround/features/administration/application/create_admin_user_state.dart';
import 'package:beenaround/features/administration/domain/admin_user.dart';
import 'package:beenaround/features/administration/domain/admin_user_create_request.dart';
import 'package:beenaround/features/administration/domain/admin_user_creation_failure.dart';
import 'package:beenaround/features/administration/domain/admin_users_page.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/administration/presentation/pages/add_user_page.dart';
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

const validPassword = 'secure-password-123';

final createdUser = AdminUser(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'johndoe',
  email: 'john@example.com',
  displayName: 'John Doe',
  isActive: true,
  isAdmin: false,
  createdAt: DateTime.utc(2026, 11, 27),
);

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

class FakeUserManagementRepository implements UserManagementRepository {
  Future<AdminUser> Function(AdminUserCreateRequest request)? onCreate;

  final requests = <AdminUserCreateRequest>[];

  @override
  Future<AdminUser> createUser(AdminUserCreateRequest request) {
    requests.add(request);

    final handler = onCreate;

    if (handler == null) {
      throw UnimplementedError('Create handler not configured.');
    }

    return handler(request);
  }

  @override
  Future<AdminUsersPage> getUsers({
    String? search,
    bool? isActive,
    bool? isAdmin,
    int limit = 25,
    int offset = 0,
  }) {
    throw UnimplementedError();
  }
}

class TestHarness {
  TestHarness({
    required this.authCubit,
    required this.createCubit,
    required this.repository,
  });

  final AuthCubit authCubit;
  final CreateAdminUserCubit createCubit;
  final FakeUserManagementRepository repository;

  Future<void> dispose() async {
    if (!createCubit.isClosed) {
      await createCubit.close();
    }

    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  }
}

Future<TestHarness> createHarness(
  FakeUserManagementRepository repository,
) async {
  final authCubit = AuthCubit(
    sessionRepository: FakeSessionRepository(),
    tokenStorage: null,
    isWeb: true,
  );

  await authCubit.acceptLogin(const LoginResult(user: adminIdentity));

  final createCubit = CreateAdminUserCubit(
    repository: repository,
    authCubit: authCubit,
  );

  return TestHarness(
    authCubit: authCubit,
    createCubit: createCubit,
    repository: repository,
  );
}

Future<void> pumpForm(WidgetTester tester, TestHarness harness) async {
  await tester.binding.setSurfaceSize(const Size(900, 1100));

  addTearDown(() async {
    await tester.binding.setSurfaceSize(null);
  });

  await tester.pumpWidget(
    BlocProvider<CreateAdminUserCubit>.value(
      value: harness.createCubit,
      child: MaterialApp(
        theme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
        home: const AddUserPage(),
      ),
    ),
  );
}

Future<void> fillValidForm(WidgetTester tester) async {
  await tester.enterText(find.byKey(const Key('add-user-username')), 'johndoe');

  await tester.enterText(
    find.byKey(const Key('add-user-email')),
    'john@example.com',
  );

  await tester.enterText(
    find.byKey(const Key('add-user-display-name')),
    'John Doe',
  );

  await tester.enterText(
    find.byKey(const Key('add-user-password')),
    validPassword,
  );

  await tester.pump();
}

Future<void> submitForm(WidgetTester tester) async {
  final submit = find.byKey(const Key('add-user-submit'));

  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pump();
}

void main() {
  group('AddUserPage', () {
    testWidgets('renders required account fields', (tester) async {
      final repository = FakeUserManagementRepository();
      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      expect(find.text('Add User'), findsOneWidget);
      expect(find.text('Username *'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Display Name'), findsOneWidget);
      expect(find.text('Password *'), findsOneWidget);
      expect(find.text('Active Account'), findsOneWidget);
      expect(find.text('Administrator'), findsOneWidget);
      expect(find.text('Create User'), findsOneWidget);
    });

    testWidgets('empty required fields prevent submission', (tester) async {
      final repository = FakeUserManagementRepository();
      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await submitForm(tester);

      expect(find.text('Username is required.'), findsOneWidget);
      expect(
        find.text('Password must contain at least 12 characters.'),
        findsOneWidget,
      );

      expect(repository.requests, isEmpty);
    });

    testWidgets('invalid username prevents submission', (tester) async {
      final repository = FakeUserManagementRepository();
      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      await tester.enterText(
        find.byKey(const Key('add-user-username')),
        'john-doe',
      );

      await tester.enterText(
        find.byKey(const Key('add-user-password')),
        validPassword,
      );

      await submitForm(tester);

      expect(
        find.text('Use letters, numbers and underscores only.'),
        findsOneWidget,
      );

      expect(repository.requests, isEmpty);
    });

    testWidgets('short password prevents submission', (tester) async {
      final repository = FakeUserManagementRepository();
      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      await tester.enterText(
        find.byKey(const Key('add-user-username')),
        'johndoe',
      );

      await tester.enterText(
        find.byKey(const Key('add-user-password')),
        'short',
      );

      await submitForm(tester);

      expect(
        find.text('Password must contain at least 12 characters.'),
        findsOneWidget,
      );

      expect(repository.requests, isEmpty);
    });

    testWidgets('optional email and display name can be empty', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) async => createdUser;

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      await tester.enterText(
        find.byKey(const Key('add-user-username')),
        'johndoe',
      );

      await tester.enterText(
        find.byKey(const Key('add-user-password')),
        validPassword,
      );

      await submitForm(tester);
      await tester.pump();

      expect(repository.requests, hasLength(1));

      final payload = repository.requests.single.toJson();

      expect(payload['email'], isNull);
      expect(payload['display_name'], isNull);
    });

    testWidgets('password whitespace is preserved', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) async => createdUser;

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      await tester.enterText(
        find.byKey(const Key('add-user-username')),
        'johndoe',
      );

      await tester.enterText(
        find.byKey(const Key('add-user-password')),
        '  secure-password-123  ',
      );

      await submitForm(tester);
      await tester.pump();

      expect(repository.requests.single.password, '  secure-password-123  ');
    });

    testWidgets('submitting disables the form and prevents duplicates', (
      tester,
    ) async {
      final repository = FakeUserManagementRepository();

      final pending = Completer<AdminUser>();

      repository.onCreate = (_) => pending.future;

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(harness.createCubit.state.isSubmitting, isTrue);

      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('add-user-submit')))
            .onPressed,
        isNull,
      );

      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('add-user-username')))
            .enabled,
        isFalse,
      );

      expect(repository.requests, hasLength(1));

      pending.complete(createdUser);

      await tester.pump();
    });

    testWidgets('409 displays conflict and permits correction', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) {
        throw const AdminUserCreationException(
          AdminUserCreationFailure.conflict,
        );
      };

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(find.text('Username or email is already in use.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('add-user-username')),
        'anotheruser',
      );

      await tester.pump();

      expect(find.text('Username or email is already in use.'), findsNothing);

      expect(harness.createCubit.state.canSubmit, isTrue);
    });

    testWidgets('422 displays validation error', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) {
        throw const AdminUserCreationException(
          AdminUserCreationFailure.validation,
        );
      };

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(
        find.text('Please review the account information.'),
        findsOneWidget,
      );
    });

    testWidgets('401 disables account creation', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(harness.createCubit.state.isAccessDenied, isTrue);

      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('add-user-submit')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('403 disables account creation', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(harness.createCubit.state.isAccessDenied, isTrue);
      expect(repository.requests, hasLength(1));
    });

    testWidgets('failed connection displays an actionable message', (
      tester,
    ) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);
      await submitForm(tester);

      expect(
        find.textContaining('Unable to create the account.'),
        findsOneWidget,
      );
    });

    testWidgets('password visibility can be toggled', (tester) async {
      final repository = FakeUserManagementRepository();
      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);

      bool isPasswordObscured() {
        final passwordField = find.byKey(const Key('add-user-password'));

        final editableText = find.descendant(
          of: passwordField,
          matching: find.byType(EditableText),
        );

        return tester.widget<EditableText>(editableText).obscureText;
      }

      // Password hidden by default.
      expect(isPasswordObscured(), isTrue);

      // Show password.
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();

      expect(isPasswordObscured(), isFalse);

      // Hide password again.
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();

      expect(isPasswordObscured(), isTrue);
    });

    testWidgets('account switches are included in request', (tester) async {
      final repository = FakeUserManagementRepository();

      repository.onCreate = (_) async => createdUser;

      final harness = await createHarness(repository);

      addTearDown(harness.dispose);

      await pumpForm(tester, harness);
      await fillValidForm(tester);

      await tester.ensureVisible(find.byKey(const Key('add-user-active')));

      await tester.tap(find.byKey(const Key('add-user-active')));

      await tester.pump();

      await tester.tap(find.byKey(const Key('add-user-admin')));

      await tester.pump();

      await submitForm(tester);
      await tester.pump();

      final request = repository.requests.single;

      expect(request.isActive, isFalse);
      expect(request.isAdmin, isTrue);
    });
  });
}
