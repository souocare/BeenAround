import 'dart:async';

import 'package:beenaround/features/administration/application/instance_settings_cubit.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_repository.dart';
import 'package:beenaround/features/administration/presentation/navigation/open_instance_settings.dart';
import 'package:beenaround/features/administration/presentation/pages/instance_settings_page.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fixtures/instance_settings_fixture.dart';

void main() {
  late FakeInstanceSettingsRepository repository;
  late FakeSessionRepository sessionRepository;
  late AuthCubit authCubit;
  late InstanceSettings original;

  const openPageKey = Key('open-instance-settings');

  final page = find.byType(InstanceSettingsPage);

  final nameField = find.byKey(const Key('instance-settings-name'));

  final descriptionField = find.byKey(
    const Key('instance-settings-description'),
  );

  final registrationSwitch = find.byKey(
    const Key('instance-settings-public-registration'),
  );

  final saveButton = find.byKey(const Key('instance-settings-save'));

  final discardButton = find.byKey(const Key('instance-settings-discard'));

  final retryButton = find.byKey(const Key('instance-settings-retry'));

  final backButton = find.byWidgetPredicate(
    (widget) => widget is IconButton && widget.tooltip == 'Back',
  );

  setUp(() async {
    original = createSettings();

    repository = FakeInstanceSettingsRepository()..onGet = () async => original;

    sessionRepository = FakeSessionRepository();

    authCubit = AuthCubit(
      sessionRepository: sessionRepository,
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: adminUser));
  });

  tearDown(() async {
    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  });

  Future<void> pumpNavigationHost(
    WidgetTester tester, {
    bool provideRepository = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1000);

    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    // Dependencies deliberately live below the Navigator.
    //
    // The navigation helper must capture them before pushing
    // the administrative route.
    Widget home = Builder(
      builder: (context) {
        return Scaffold(
          body: Center(
            child: FilledButton(
              key: openPageKey,
              onPressed: () {
                unawaited(openInstanceSettings(context));
              },
              child: const Text('Open Instance Settings'),
            ),
          ),
        );
      },
    );

    home = BlocProvider<AuthCubit>.value(value: authCubit, child: home);

    if (provideRepository) {
      home = RepositoryProvider<InstanceSettingsRepository>.value(
        value: repository,
        child: home,
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(useMaterial3: true, platform: TargetPlatform.android),
        home: home,
      ),
    );
  }

  Future<void> openPage(WidgetTester tester, {bool settle = true}) async {
    await tester.tap(find.byKey(openPageKey));
    await tester.pump();

    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
    }

    expect(page, findsOneWidget);
  }

  InstanceSettingsCubit currentCubit(WidgetTester tester) {
    return tester.element(page).read<InstanceSettingsCubit>();
  }

  String fieldValue(WidgetTester tester, Finder finder) {
    return tester.widget<TextField>(finder).controller!.text;
  }

  void expectPageClosed() {
    expect(page, findsNothing);
    expect(nameField, findsNothing);
    expect(descriptionField, findsNothing);
    expect(registrationSwitch, findsNothing);
    expect(saveButton, findsNothing);
    expect(discardButton, findsNothing);
    expect(find.byKey(openPageKey), findsOneWidget);
  }

  void expectOriginalSettings(WidgetTester tester) {
    expect(fieldValue(tester, nameField), original.instanceName);

    expect(
      fieldValue(tester, descriptionField),
      original.instanceDescription ?? '',
    );

    expect(
      tester.widget<SwitchListTile>(registrationSwitch).value,
      original.allowPublicRegistration,
    );
  }

  Future<void> flushNavigation(WidgetTester tester) async {
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> invalidateSession(WidgetTester tester) async {
    final generation = authCubit.sessionGeneration;

    await tester.runAsync(() async {
      await authCubit
          .invalidateSession(expectedGeneration: generation)
          .timeout(const Duration(seconds: 5));
    });

    expect(authCubit.sessionGeneration, generation + 1);
    expect(authCubit.state.isAuthenticated, isFalse);

    await flushNavigation(tester);
  }

  Future<void> logout(WidgetTester tester) async {
    await tester.runAsync(() async {
      await authCubit.logout().timeout(const Duration(seconds: 5));
    });

    expect(authCubit.state.isAuthenticated, isFalse);

    await flushNavigation(tester);
  }

  Future<void> revalidateIdentity(
    WidgetTester tester,
    AuthenticatedUser user,
  ) async {
    final generation = authCubit.sessionGeneration;

    sessionRepository.currentUser = user;

    final result = await tester.runAsync(() async {
      return authCubit
          .revalidateAuthenticatedIdentity(
            expectedSessionGeneration: generation,
          )
          .timeout(const Duration(seconds: 5));
    });

    expect(result, isTrue);
    expect(authCubit.sessionGeneration, generation);
    expect(authCubit.state.user?.id, user.id);
    expect(authCubit.state.user?.isAdmin, user.isAdmin);

    await flushNavigation(tester);
  }

  Future<void> replaceSession(
    WidgetTester tester,
    AuthenticatedUser user,
  ) async {
    final generation = authCubit.sessionGeneration;

    await authCubit.acceptLogin(LoginResult(user: user));

    expect(authCubit.sessionGeneration, generation + 1);

    await flushNavigation(tester);
  }

  Future<void> editName(WidgetTester tester, String value) async {
    await tester.ensureVisible(nameField);
    await tester.pumpAndSettle();

    await tester.enterText(nameField, value);
    await tester.pumpAndSettle();
  }

  Future<void> startSave(
    WidgetTester tester,
    Completer<InstanceSettings> pending,
  ) async {
    repository.onUpdate = (_) => pending.future;

    await editName(tester, 'Updated travel instance');

    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();

    await tester.tap(saveButton);
    await tester.pump();

    expect(currentCubit(tester).state.isSaving, isTrue);
    expect(repository.updateCalls, 1);
  }

  group('Instance Settings navigation - Opening and loading', () {
    testWidgets('opens settings for an authenticated administrator', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      expectOriginalSettings(tester);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
    });

    testWidgets('does not load settings before opening the route', (
      tester,
    ) async {
      await pumpNavigationHost(tester);

      expect(repository.getCalls, 0);
      expect(page, findsNothing);

      await openPage(tester);

      expect(repository.getCalls, 1);
    });

    testWidgets('captures dependencies below the Navigator', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      expect(currentCubit(tester).state.hasSettings, isTrue);
      expectOriginalSettings(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows loading until the initial request completes', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      await pumpNavigationHost(tester);
      await openPage(tester, settle: false);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(nameField, findsNothing);
      expect(repository.getCalls, 1);

      pending.complete(original);

      await tester.pumpAndSettle();

      expectOriginalSettings(tester);
      expect(repository.getCalls, 1);
    });

    testWidgets('allows retry after a recoverable loading failure', (
      tester,
    ) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpNavigationHost(tester);
      await openPage(tester);

      expect(find.text('Unable to load instance settings'), findsOneWidget);

      expect(nameField, findsNothing);
      expect(retryButton, findsOneWidget);

      repository.onGet = () async => original;

      await tester.tap(retryButton);
      await tester.pumpAndSettle();

      expectOriginalSettings(tester);
      expect(repository.getCalls, 2);
    });
  });

  group('Instance Settings navigation - Authorization', () {
    testWidgets('regular user cannot open settings', (tester) async {
      await authCubit.acceptLogin(const LoginResult(user: regularUser));

      await pumpNavigationHost(tester);

      await tester.tap(find.byKey(openPageKey));
      await tester.pumpAndSettle();

      expectPageClosed();
      expect(repository.getCalls, 0);
    });

    testWidgets('unauthenticated user cannot open settings', (tester) async {
      await invalidateSession(tester);
      await pumpNavigationHost(tester);

      await tester.tap(find.byKey(openPageKey));
      await tester.pumpAndSettle();

      expectPageClosed();
      expect(repository.getCalls, 0);
    });

    testWidgets('closed authentication Cubit cannot open settings', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await authCubit.close().timeout(const Duration(seconds: 5));
      });

      expect(authCubit.isClosed, isTrue);

      await pumpNavigationHost(tester);

      await tester.tap(find.byKey(openPageKey));
      await tester.pumpAndSettle();

      expectPageClosed();
      expect(repository.getCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects unauthorized access before resolving repository', (
      tester,
    ) async {
      await authCubit.acceptLogin(const LoginResult(user: regularUser));

      await pumpNavigationHost(tester, provideRepository: false);

      await tester.tap(find.byKey(openPageKey));
      await tester.pumpAndSettle();

      expectPageClosed();
      expect(repository.getCalls, 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('Instance Settings navigation - Authentication lifecycle', () {
    testWidgets('removes route after logout', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await logout(tester);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('removes route after session invalidation', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await invalidateSession(tester);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('removes route when administrator privileges are revoked', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await revalidateIdentity(tester, demotedAdmin);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('removes route when another administrator logs in', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await replaceSession(tester, secondAdmin);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('removes route when the same administrator logs in again', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await replaceSession(tester, adminUser);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('removes route when a regular user replaces administrator', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await replaceSession(tester, regularUser);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('discards unsaved edits after session invalidation', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await editName(tester, 'Unsaved administrative name');

      expect(cubit.state.hasChanges, isTrue);

      await invalidateSession(tester);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
      expect(repository.updateCalls, 0);

      expect(find.text('Discard unsaved changes?'), findsNothing);
    });

    testWidgets('discards unsaved edits after privilege revocation', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await editName(tester, 'Unsaved administrative name');

      expect(cubit.state.hasChanges, isTrue);

      await revalidateIdentity(tester, demotedAdmin);

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
      expect(repository.updateCalls, 0);

      expect(find.text('Discard unsaved changes?'), findsNothing);
    });
  });

  group('Instance Settings navigation - Identity preservation', () {
    testWidgets('preserves route when display name changes', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);
      final snapshot = cubit.state.settings;

      await revalidateIdentity(
        tester,
        AuthenticatedUser(
          id: adminUser.id,
          username: adminUser.username,
          displayName: 'Updated Administrator',
          isAdmin: true,
        ),
      );

      expect(page, findsOneWidget);
      expect(currentCubit(tester), same(cubit));
      expect(cubit.state.settings, same(snapshot));
      expect(repository.getCalls, 1);
      expect(cubit.isClosed, isFalse);
    });

    testWidgets('preserves draft when username changes', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await editName(tester, 'Unsaved instance name');

      final draft = cubit.state.draft;

      await revalidateIdentity(
        tester,
        AuthenticatedUser(
          id: adminUser.id,
          username: 'updatedadmin',
          displayName: adminUser.displayName,
          isAdmin: true,
        ),
      );

      expect(page, findsOneWidget);
      expect(currentCubit(tester), same(cubit));
      expect(cubit.state.draft, same(draft));
      expect(cubit.state.hasChanges, isTrue);
      expect(fieldValue(tester, nameField), 'Unsaved instance name');
      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
    });

    testWidgets('preserves route when identity is unchanged', (tester) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);
      final snapshot = cubit.state.settings;

      await revalidateIdentity(tester, adminUser);

      expect(page, findsOneWidget);
      expect(currentCubit(tester), same(cubit));
      expect(cubit.state.settings, same(snapshot));
      expect(repository.getCalls, 1);
    });
  });

  group('Instance Settings navigation - Route ownership and disposal', () {
    testWidgets('disposes route-owned Cubit after normal navigation', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final cubit = currentCubit(tester);

      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expectPageClosed();
      expect(cubit.isClosed, isTrue);
    });

    testWidgets('creates a fresh Cubit when reopening settings', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final firstCubit = currentCubit(tester);

      await tester.tap(backButton);
      await tester.pumpAndSettle();

      expect(firstCubit.isClosed, isTrue);

      await openPage(tester);

      final secondCubit = currentCubit(tester);

      expect(secondCubit, isNot(same(firstCubit)));
      expect(secondCubit.isClosed, isFalse);
      expect(repository.getCalls, 2);
      expectOriginalSettings(tester);
    });

    testWidgets('reopening loads the latest server configuration', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      await tester.tap(backButton);
      await tester.pumpAndSettle();

      repository.onGet = () async {
        return createSettings(
          instanceName: 'Latest server configuration',
          allowPublicRegistration: true,
        );
      };

      await openPage(tester);

      expect(fieldValue(tester, nameField), 'Latest server configuration');

      expect(tester.widget<SwitchListTile>(registrationSwitch).value, isTrue);

      expect(repository.getCalls, 2);
      expect(currentCubit(tester).state.hasChanges, isFalse);
    });

    testWidgets('new administrator session receives a fresh editor', (
      tester,
    ) async {
      await pumpNavigationHost(tester);
      await openPage(tester);

      final firstCubit = currentCubit(tester);

      await editName(tester, 'Previous session draft');

      await replaceSession(tester, secondAdmin);

      expectPageClosed();
      expect(firstCubit.isClosed, isTrue);

      await openPage(tester);

      expect(currentCubit(tester), isNot(same(firstCubit)));
      expectOriginalSettings(tester);
      expect(currentCubit(tester).state.hasChanges, isFalse);
      expect(repository.getCalls, 2);
      expect(repository.updateCalls, 0);
    });
  });

  group('Instance Settings navigation - Pending GET operations', () {
    for (final completeWithError in [false, true]) {
      final outcome = completeWithError ? 'failure' : 'success';

      testWidgets('ignores GET $outcome after session invalidation', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        await pumpNavigationHost(tester);
        await openPage(tester, settle: false);

        final cubit = currentCubit(tester);

        await invalidateSession(tester);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(createSettings(instanceName: 'Stale configuration'));
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Stale configuration'), findsNothing);
        expect(repository.getCalls, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ignores GET $outcome after privilege revocation', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        await pumpNavigationHost(tester);
        await openPage(tester, settle: false);

        final cubit = currentCubit(tester);

        await revalidateIdentity(tester, demotedAdmin);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(createSettings(instanceName: 'Stale configuration'));
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Stale configuration'), findsNothing);
        expect(repository.getCalls, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ignores GET $outcome after administrator replacement', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        await pumpNavigationHost(tester);
        await openPage(tester, settle: false);

        final cubit = currentCubit(tester);

        await replaceSession(tester, secondAdmin);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(createSettings(instanceName: 'Stale configuration'));
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Stale configuration'), findsNothing);
        expect(repository.getCalls, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('Instance Settings navigation - Pending PATCH operations', () {
    for (final completeWithError in [false, true]) {
      final outcome = completeWithError ? 'failure' : 'success';

      testWidgets('ignores PATCH $outcome after session invalidation', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        await pumpNavigationHost(tester);
        await openPage(tester);

        final cubit = currentCubit(tester);

        await startSave(tester, pending);
        await invalidateSession(tester);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(
            createSettings(instanceName: 'Stale saved configuration'),
          );
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Instance settings saved.'), findsNothing);
        expect(find.text('Unable to save changes'), findsNothing);
        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ignores PATCH $outcome after privilege revocation', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        await pumpNavigationHost(tester);
        await openPage(tester);

        final cubit = currentCubit(tester);

        await startSave(tester, pending);
        await revalidateIdentity(tester, demotedAdmin);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(
            createSettings(instanceName: 'Stale saved configuration'),
          );
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Instance settings saved.'), findsNothing);
        expect(find.text('Unable to save changes'), findsNothing);
        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      });

      testWidgets('ignores PATCH $outcome after administrator replacement', (
        tester,
      ) async {
        final pending = Completer<InstanceSettings>();

        await pumpNavigationHost(tester);
        await openPage(tester);

        final cubit = currentCubit(tester);

        await startSave(tester, pending);
        await replaceSession(tester, secondAdmin);

        expectPageClosed();
        expect(cubit.isClosed, isTrue);

        if (completeWithError) {
          pending.completeError(
            const AdministrationException(AdministrationFailure.unavailable),
          );
        } else {
          pending.complete(
            createSettings(instanceName: 'Stale saved configuration'),
          );
        }

        await flushNavigation(tester);

        expectPageClosed();
        expect(find.text('Instance settings saved.'), findsNothing);
        expect(find.text('Unable to save changes'), findsNothing);
        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
