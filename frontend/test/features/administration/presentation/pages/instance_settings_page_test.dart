import 'dart:async';

import 'package:beenaround/features/administration/application/instance_settings_cubit.dart';
import 'package:beenaround/features/administration/application/instance_settings_state.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_failure.dart';
import 'package:beenaround/features/administration/presentation/pages/instance_settings_page.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/cupertino.dart';

import '../../fixtures/instance_settings_fixture.dart';

void main() {
  late FakeInstanceSettingsRepository repository;
  late FakeSessionRepository sessionRepository;
  late AuthCubit authCubit;
  late InstanceSettingsCubit cubit;
  late InstanceSettings original;

  const openPageKey = Key('open-instance-settings');

  const updatedAtKey = Key('instance-settings-updated-at');
  const retryKey = Key('instance-settings-retry');
  const saveFailureKey = Key('instance-settings-save-failure');

  final nameField = find.byKey(const Key('instance-settings-name'));

  final descriptionField = find.byKey(
    const Key('instance-settings-description'),
  );

  final saveButton = find.byKey(const Key('instance-settings-save'));

  final discardButton = find.byKey(const Key('instance-settings-discard'));

  final registrationSwitch = find.byKey(
    const Key('instance-settings-public-registration'),
  );
  final registrationControl = find.descendant(
    of: registrationSwitch,
    matching: find.byType(Switch),
  );

  final registrationDialog = find.byKey(
    const Key('instance-settings-enable-registration-dialog'),
  );

  final registrationConfirmButton = find.byKey(
    const Key('instance-settings-enable-registration-confirm'),
  );

  final registrationCancelButton = find.byKey(
    const Key('instance-settings-enable-registration-cancel'),
  );

  final discardDialog = find.byKey(
    const Key('instance-settings-discard-dialog'),
  );

  final discardConfirmButton = find.byKey(
    const Key('instance-settings-discard-confirm'),
  );

  final discardCancelButton = find.byKey(
    const Key('instance-settings-discard-cancel'),
  );

  final leaveDialog = find.byKey(const Key('instance-settings-leave-dialog'));

  final leaveConfirmButton = find.byKey(
    const Key('instance-settings-leave-confirm'),
  );

  final leaveCancelButton = find.byKey(
    const Key('instance-settings-leave-cancel'),
  );
  final backButton = find.byWidgetPredicate(
    (widget) => widget is IconButton && widget.tooltip == 'Back',
  );
  final settingsScrollArea = find.byKey(
    const Key('instance-settings-scroll-area'),
  );

  final settingsScrollable = find
      .descendant(of: settingsScrollArea, matching: find.byType(Scrollable))
      .first;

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

    cubit = InstanceSettingsCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    if (!authCubit.isClosed) {
      await authCubit.close();
    }
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    bool load = true,
    bool settle = true,
    Brightness brightness = Brightness.light,
    TargetPlatform platform = TargetPlatform.android,
    Size viewport = const Size(800, 1000),
    double textScale = 1.0,
    double keyboardHeight = 0.0,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = viewport;

    tester.view.viewInsets = FakeViewPadding(bottom: keyboardHeight);

    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetViewInsets);

    if (load) {
      unawaited(cubit.loadSettings());
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          brightness: brightness,
          platform: platform,
        ),
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          );
        },
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: FilledButton(
                  key: openPageKey,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) {
                          return BlocProvider.value(
                            value: cubit,
                            child: const InstanceSettingsPage(),
                          );
                        },
                      ),
                    );
                  },
                  child: const Text('Open settings'),
                ),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.byKey(openPageKey));

    await tester.pump();

    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  String fieldValue(WidgetTester tester, Finder finder) {
    return tester.widget<TextField>(finder).controller!.text;
  }

  bool isSaveEnabled(WidgetTester tester) {
    expect(saveButton, findsOneWidget);

    return tester.widget<FilledButton>(saveButton).onPressed != null;
  }

  bool isDiscardEnabled(WidgetTester tester) {
    expect(discardButton, findsOneWidget);

    return tester.widget<TextButton>(discardButton).onPressed != null;
  }

  void expectNoEditableSettings() {
    expect(nameField, findsNothing);
    expect(descriptionField, findsNothing);
    expect(saveButton, findsNothing);
    expect(discardButton, findsNothing);
    expect(find.byKey(updatedAtKey), findsNothing);
  }

  bool isRegistrationEnabled(WidgetTester tester) {
    expect(registrationSwitch, findsOneWidget);

    return tester.widget<SwitchListTile>(registrationSwitch).value;
  }

  Future<void> tapDialogAction(WidgetTester tester, Finder button) async {
    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  bool canEditRegistration(WidgetTester tester) {
    expect(registrationSwitch, findsOneWidget);

    return tester.widget<SwitchListTile>(registrationSwitch).onChanged != null;
  }

  Future<void> tapBack(WidgetTester tester) async {
    expect(backButton, findsOneWidget);

    await tester.tap(backButton);
    await tester.pumpAndSettle();
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  void expectSettingsPageVisible() {
    expect(find.byType(InstanceSettingsPage), findsOneWidget);
    expect(find.byKey(openPageKey), findsNothing);
  }

  void expectSettingsPageClosed() {
    expect(find.byType(InstanceSettingsPage), findsNothing);
    expect(find.byKey(openPageKey), findsOneWidget);
  }

  void expectOriginalDraft(WidgetTester tester) {
    expect(fieldValue(tester, nameField), original.instanceName);

    expect(
      fieldValue(tester, descriptionField),
      original.instanceDescription ?? '',
    );

    expect(isRegistrationEnabled(tester), original.allowPublicRegistration);

    expect(cubit.state.hasChanges, isFalse);
    expect(isSaveEnabled(tester), isFalse);
    expect(isDiscardEnabled(tester), isFalse);
  }

  Future<void> resizeViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;

    await tester.pumpAndSettle();
  }

  Future<void> setKeyboardHeight(WidgetTester tester, double height) async {
    tester.view.viewInsets = FakeViewPadding(bottom: height);

    await tester.pumpAndSettle();
  }

  void expectNoLayoutExceptions(WidgetTester tester) {
    expect(tester.takeException(), isNull);
  }

  Future<void> expectReachable(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      expect(settingsScrollArea, findsOneWidget);

      await tester.scrollUntilVisible(
        finder,
        150,
        scrollable: settingsScrollable,
        maxScrolls: 50,
        duration: const Duration(milliseconds: 50),
      );

      await tester.pumpAndSettle();
    }

    expect(finder, findsOneWidget);

    await Scrollable.ensureVisible(
      tester.element(finder),
      alignment: 0.5,
      duration: Duration.zero,
    );

    await tester.pumpAndSettle();

    expect(
      finder.hitTestable(),
      findsOneWidget,
      reason: 'The widget must be reachable after scrolling.',
    );

    expectNoLayoutExceptions(tester);
  }

  Future<void> tapDiscard(WidgetTester tester) async {
    await expectReachable(tester, discardButton);

    await tester.tap(discardButton);
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester, {bool settle = true}) async {
    await expectReachable(tester, saveButton);

    await tester.tap(saveButton);
    await tester.pump();

    if (settle) {
      await tester.pumpAndSettle();
    }
  }

  Future<void> editName(WidgetTester tester, String value) async {
    await expectReachable(tester, nameField);

    await tester.enterText(nameField, value);
    await tester.pumpAndSettle();
  }

  Future<void> editDescription(WidgetTester tester, String value) async {
    await expectReachable(tester, descriptionField);

    await tester.enterText(descriptionField, value);
    await tester.pumpAndSettle();
  }

  Future<void> toggleRegistration(WidgetTester tester) async {
    final previousValue = isRegistrationEnabled(tester);

    await expectReachable(tester, registrationControl);

    await tester.tap(registrationControl);
    await tester.pumpAndSettle();

    expect(
      isRegistrationEnabled(tester),
      !previousValue,
      reason: 'Tapping the registration switch must change its value.',
    );
  }

  TextEditingController fieldController(WidgetTester tester, Finder finder) {
    expect(finder, findsOneWidget);

    return tester.widget<TextField>(finder).controller!;
  }

  EditableText editableField(WidgetTester tester, Finder finder) {
    final editable = find.descendant(
      of: finder,
      matching: find.byType(EditableText),
    );

    expect(editable, findsOneWidget);

    return tester.widget<EditableText>(editable);
  }

  bool fieldHasFocus(WidgetTester tester, Finder finder) {
    return editableField(tester, finder).focusNode.hasFocus;
  }

  Future<void> focusField(WidgetTester tester, Finder finder) async {
    await expectReachable(tester, finder);

    await tester.showKeyboard(finder);
    await tester.pumpAndSettle();

    expect(fieldHasFocus(tester, finder), isTrue);
  }

  Future<void> updateEditingValue(
    WidgetTester tester,
    Finder finder,
    TextEditingValue value,
  ) async {
    await focusField(tester, finder);

    tester.testTextInput.updateEditingValue(value);

    await tester.pumpAndSettle();
  }

  Future<void> flushAdministrativeInvalidation(WidgetTester tester) async {
    // Process authentication and administrative state events.
    await tester.pump();

    expect(cubit.state.phase, InstanceSettingsPhase.initial);
    expect(cubit.state.settings, isNull);
    expect(cubit.state.draft, isNull);

    // Render the invalidated state and dispose the editor.
    await tester.pump();
  }

  Future<void> invalidatePageSession(WidgetTester tester) async {
    final generation = authCubit.sessionGeneration;

    await tester.runAsync(() async {
      await authCubit
          .invalidateSession(expectedGeneration: generation)
          .timeout(const Duration(seconds: 5));
    });

    expect(authCubit.sessionGeneration, generation + 1);
    expect(authCubit.state.isAuthenticated, isFalse);
    expect(authCubit.state.user, isNull);

    await flushAdministrativeInvalidation(tester);
  }

  Future<void> demotePageAdministrator(WidgetTester tester) async {
    final generation = authCubit.sessionGeneration;

    sessionRepository.currentUser = demotedAdmin;

    final revalidated = await tester.runAsync(() async {
      return authCubit
          .revalidateAuthenticatedIdentity(
            expectedSessionGeneration: generation,
          )
          .timeout(const Duration(seconds: 5));
    });

    expect(revalidated, isTrue);
    expect(authCubit.sessionGeneration, generation);
    expect(authCubit.state.isAuthenticated, isTrue);
    expect(authCubit.state.user?.id, adminUser.id);
    expect(authCubit.state.user?.isAdmin, isFalse);

    await flushAdministrativeInvalidation(tester);
  }

  Future<void> flushDialogRemoval(WidgetTester tester) async {
    // Process state notifications and rebuild the owning page.
    await tester.pump();
    await tester.pump();

    // Process dialog removal scheduled during editor disposal.
    await tester.pump();

    // Allow remaining route transitions to finish.
    await tester.pump(const Duration(milliseconds: 400));
  }

  void expectAdministrativeDataCleared() {
    expect(cubit.state.settings, isNull);
    expect(cubit.state.draft, isNull);
    expect(cubit.state.hasSettings, isFalse);
    expect(cubit.state.hasChanges, isFalse);
    expect(cubit.state.canEdit, isFalse);
    expect(cubit.state.canSave, isFalse);
    expect(cubit.state.canDiscard, isFalse);

    expectNoEditableSettings();

    expect(registrationSwitch, findsNothing);
    expect(find.byKey(saveFailureKey), findsNothing);

    expect(find.text('Instance settings saved.'), findsNothing);
  }

  group('InstanceSettingsPage - Loading', () {
    testWidgets('renders the initial loading state', (tester) async {
      await pumpPage(tester, load: false, settle: false);

      expect(find.text('Instance Settings'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      expectNoEditableSettings();

      expect(repository.getCalls, 0);
      expect(repository.updateCalls, 0);
    });

    testWidgets('renders loading while GET is pending', (tester) async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      await pumpPage(tester, settle: false);

      expect(cubit.state.isLoading, isTrue);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      expectNoEditableSettings();

      pending.complete(original);

      await tester.pumpAndSettle();

      expect(nameField, findsOneWidget);
      expect(descriptionField, findsOneWidget);
      expect(repository.getCalls, 1);
    });

    testWidgets('renders the confirmed configuration', (tester) async {
      await pumpPage(tester);

      expect(find.text('Instance Settings'), findsOneWidget);

      expect(fieldValue(tester, nameField), 'BeenAround');
      expect(fieldValue(tester, descriptionField), 'Our travel history.');

      expect(
        tester.widget<Text>(find.byKey(updatedAtKey)).data,
        '29 Nov 2026, 00:00:00 UTC',
      );

      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
    });

    testWidgets('renders an absent description as empty', (tester) async {
      original = createSettings(instanceDescription: null);

      await pumpPage(tester);

      expect(fieldValue(tester, descriptionField), isEmpty);
      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('does not reload when the form rebuilds', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Together');
      await editDescription(tester, 'Exploring the world.');

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
    });
  });

  group('InstanceSettingsPage - Load failures', () {
    testWidgets('renders a recoverable connection failure', (tester) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      expect(find.text('Unable to load instance settings'), findsOneWidget);

      expect(
        find.text('Unable to connect to the server. Please try again.'),
        findsOneWidget,
      );

      expect(find.byKey(retryKey), findsOneWidget);

      expectNoEditableSettings();
    });

    testWidgets('renders an unexpected load failure', (tester) async {
      repository.onGet = () async {
        throw StateError('Internal repository error');
      };

      await pumpPage(tester);

      expect(find.text('Unable to load instance settings'), findsOneWidget);

      expect(
        find.text('The instance configuration could not be retrieved.'),
        findsOneWidget,
      );

      expect(find.textContaining('Internal repository error'), findsNothing);

      expectNoEditableSettings();
    });

    testWidgets('retries a failed load successfully', (tester) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      repository.onGet = () async => original;

      await tester.tap(find.byKey(retryKey));
      await tester.pumpAndSettle();

      expect(repository.getCalls, 2);

      expect(fieldValue(tester, nameField), 'BeenAround');
      expect(find.byKey(retryKey), findsNothing);
    });

    testWidgets('renders unauthorized without administrative data', (
      tester,
    ) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      await pumpPage(tester);

      expect(find.text('Session no longer authorized'), findsOneWidget);

      expect(find.byKey(retryKey), findsNothing);

      expectNoEditableSettings();
    });

    testWidgets('renders forbidden without administrative data', (
      tester,
    ) async {
      repository.onGet = () async {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      await pumpPage(tester);

      expect(find.text('Access denied'), findsOneWidget);
      expect(find.byKey(retryKey), findsNothing);

      expectNoEditableSettings();
    });
  });

  group('InstanceSettingsPage - Editing and validation', () {
    testWidgets('editing the name updates the draft', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      expect(cubit.state.draft?.instanceName, 'Travel Together');

      expect(cubit.state.settings, same(original));
      expect(isSaveEnabled(tester), isTrue);
      expect(isDiscardEnabled(tester), isTrue);

      expect(repository.updateCalls, 0);
    });

    testWidgets('editing the description updates the draft', (tester) async {
      await pumpPage(tester);

      await editDescription(tester, 'Exploring the world.');

      expect(cubit.state.draft?.instanceDescription, 'Exploring the world.');

      expect(isSaveEnabled(tester), isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('clearing the description is a valid change', (tester) async {
      await pumpPage(tester);

      await editDescription(tester, '');

      expect(cubit.state.draft?.normalizedDescription, isNull);
      expect(isSaveEnabled(tester), isTrue);
    });

    testWidgets('an empty name prevents saving', (tester) async {
      await pumpPage(tester);

      await editName(tester, '');

      expect(find.text('Instance name is required.'), findsOneWidget);

      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isTrue);

      expect(repository.updateCalls, 0);
    });

    testWidgets('correcting an invalid name enables saving', (tester) async {
      await pumpPage(tester);

      await editName(tester, '');
      await editName(tester, 'Travel Together');

      expect(find.text('Instance name is required.'), findsNothing);

      expect(isSaveEnabled(tester), isTrue);
    });

    testWidgets('an overlong name prevents saving', (tester) async {
      await pumpPage(tester);

      await editName(tester, List.filled(101, 'a').join());

      expect(
        find.text('Instance name cannot exceed 100 characters.'),
        findsOneWidget,
      );

      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('an overlong description prevents saving', (tester) async {
      await pumpPage(tester);

      await editDescription(tester, List.filled(501, 'a').join());

      expect(
        find.text('Instance description cannot exceed 500 characters.'),
        findsOneWidget,
      );

      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('normalization-only changes do not enable saving', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, '  BeenAround  ');

      await editDescription(tester, '  Our travel history.  ');

      expect(cubit.state.hasChanges, isFalse);
      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);
    });

    testWidgets('restoring the original values disables saving', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      expect(isSaveEnabled(tester), isTrue);

      await editName(tester, 'BeenAround');

      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);
    });

    testWidgets('local edits preserve the confirmed timestamp', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      expect(
        tester.widget<Text>(find.byKey(updatedAtKey)).data,
        '29 Nov 2026, 00:00:00 UTC',
      );
    });
  });

  group('InstanceSettingsPage - Saving', () {
    testWidgets('saves only the changed normalized name', (tester) async {
      repository.onUpdate = (_) async {
        return createSettings(instanceName: 'Travel Together');
      };

      await pumpPage(tester);

      await editName(tester, '  Travel Together  ');

      await tapSave(tester);

      expect(repository.updateCalls, 1);

      expect(repository.updateRequests.single.toJson(), {
        'instance_name': 'Travel Together',
      });

      expect(fieldValue(tester, nameField), 'Travel Together');

      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);

      expect(find.text('Instance settings saved.'), findsOneWidget);
    });

    testWidgets('clearing the description sends explicit null', (tester) async {
      repository.onUpdate = (_) async {
        return createSettings(instanceDescription: null);
      };

      await pumpPage(tester);

      await editDescription(tester, '');

      await tapSave(tester);

      expect(repository.updateRequests.single.toJson(), {
        'instance_description': null,
      });

      expect(fieldValue(tester, descriptionField), isEmpty);
      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('saving both fields sends a single partial update', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        return createSettings(
          instanceName: 'Travel Together',
          instanceDescription: 'Exploring the world.',
        );
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');
      await editDescription(tester, 'Exploring the world.');

      await tapSave(tester);

      expect(repository.updateCalls, 1);

      expect(repository.updateRequests.single.toJson(), {
        'instance_name': 'Travel Together',
        'instance_description': 'Exploring the world.',
      });
    });

    testWidgets('uses the complete server-confirmed response', (tester) async {
      final confirmed = createSettings(
        instanceName: 'Server Confirmed Name',
        instanceDescription: 'Server confirmed description.',
        updatedAt: DateTime.utc(2026, 11, 30, 12, 34, 56),
      );

      repository.onUpdate = (_) async => confirmed;

      await pumpPage(tester);

      await editName(tester, 'Submitted Name');

      await tapSave(tester);

      expect(cubit.state.settings, same(confirmed));

      expect(fieldValue(tester, nameField), 'Server Confirmed Name');

      expect(
        fieldValue(tester, descriptionField),
        'Server confirmed description.',
      );

      expect(
        tester.widget<Text>(find.byKey(updatedAtKey)).data,
        '30 Nov 2026, 12:34:56 UTC',
      );

      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('disables editing while saving', (tester) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);

      expect(tester.widget<TextField>(nameField).enabled, isFalse);

      expect(tester.widget<TextField>(descriptionField).enabled, isFalse);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      expect(repository.updateCalls, 1);

      pending.complete(createSettings(instanceName: 'Travel Together'));

      await tester.pumpAndSettle();

      expect(cubit.state.isReady, isTrue);

      expect(tester.widget<TextField>(nameField).enabled, isTrue);

      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('successful saving does not leave the page', (tester) async {
      repository.onUpdate = (_) async {
        return createSettings(instanceName: 'Travel Together');
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      expect(find.byType(InstanceSettingsPage), findsOneWidget);
      expect(find.byKey(openPageKey), findsNothing);
    });
  });

  group('InstanceSettingsPage - Save failures', () {
    testWidgets('validation failure preserves the editable draft', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const InstanceSettingsException(
          InstanceSettingsFailure.validation,
        );
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);

      expect(find.byKey(saveFailureKey), findsOneWidget);

      expect(
        find.text(
          'The server rejected the submitted configuration. '
          'Please review your changes.',
        ),
        findsOneWidget,
      );

      expect(fieldValue(tester, nameField), 'Travel Together');

      expect(cubit.state.settings, same(original));
      expect(isSaveEnabled(tester), isTrue);
      expect(isDiscardEnabled(tester), isTrue);

      expect(find.text('Instance settings saved.'), findsNothing);
    });

    testWidgets('connection failure preserves unconfirmed changes', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      expect(
        find.text(
          'Unable to confirm the update with the server. '
          'Your edits have been preserved.',
        ),
        findsOneWidget,
      );

      expect(fieldValue(tester, nameField), 'Travel Together');

      expect(isSaveEnabled(tester), isTrue);
      expect(repository.updateCalls, 1);
    });

    testWidgets('unexpected failure does not expose internal details', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw StateError('Sensitive internal error');
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      expect(
        find.text(
          'The update could not be confirmed. '
          'Your edits have been preserved.',
        ),
        findsOneWidget,
      );

      expect(find.textContaining('Sensitive internal error'), findsNothing);

      expect(isSaveEnabled(tester), isTrue);
    });

    testWidgets('editing after a save failure clears the notice', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      expect(find.byKey(saveFailureKey), findsOneWidget);

      await editName(tester, 'New Travel Name');

      expect(find.byKey(saveFailureKey), findsNothing);
      expect(cubit.state.isReady, isTrue);
      expect(isSaveEnabled(tester), isTrue);
    });

    testWidgets('can retry a recoverable save failure', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Together');

      await tapSave(tester);

      repository.onUpdate = (_) async {
        return createSettings(instanceName: 'Travel Together');
      };

      await tapSave(tester);

      expect(repository.updateCalls, 2);

      expect(
        repository.updateRequests[0].toJson(),
        repository.updateRequests[1].toJson(),
      );

      expect(find.byKey(saveFailureKey), findsNothing);
      expect(isSaveEnabled(tester), isFalse);

      expect(find.text('Instance settings saved.'), findsOneWidget);
    });

    testWidgets('unauthorized save removes the editable form', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      await pumpPage(tester);

      await editName(tester, 'Private Unsaved Name');

      await tapSave(tester);

      expect(find.text('Session no longer authorized'), findsOneWidget);

      expect(cubit.state.phase, InstanceSettingsPhase.unauthorized);

      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);

      expect(find.text('Private Unsaved Name'), findsNothing);

      expectNoEditableSettings();
    });

    testWidgets('forbidden save removes the editable form', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      await pumpPage(tester);

      await editName(tester, 'Private Unsaved Name');

      await tapSave(tester);

      expect(find.text('Access denied'), findsOneWidget);

      expect(cubit.state.phase, InstanceSettingsPhase.forbidden);

      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);

      expectNoEditableSettings();
    });
  });
  group('InstanceSettingsPage - Registration confirmation', () {
    testWidgets('enabling registration only modifies the draft', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);

      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.draft?.allowPublicRegistration, isTrue);
      expect(cubit.state.settings?.allowPublicRegistration, isFalse);
      expect(cubit.state.requiresRegistrationConfirmation, isTrue);

      expect(registrationDialog, findsNothing);
      expect(isSaveEnabled(tester), isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('enabling registration requires confirmation before saving', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);
      expect(registrationConfirmButton, findsOneWidget);
      expect(registrationCancelButton, findsOneWidget);

      expect(find.text('Enable public registration?'), findsOneWidget);
      expect(find.text('Enable and save'), findsOneWidget);

      expect(repository.updateCalls, 0);
      expect(cubit.state.isSaving, isFalse);
    });

    testWidgets('cancelling registration confirmation preserves the draft', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      await tapDialogAction(tester, registrationCancelButton);

      expect(registrationDialog, findsNothing);
      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
      expect(isSaveEnabled(tester), isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('dismissing registration confirmation preserves the draft', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      await systemBack(tester);

      expect(registrationDialog, findsNothing);
      expectSettingsPageVisible();

      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('confirming registration sends the update', (tester) async {
      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: true);

      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 1);

      expect(repository.updateRequests.single.toJson(), {
        'allow_public_registration': true,
      });

      expect(registrationDialog, findsNothing);
      expect(cubit.state.settings?.allowPublicRegistration, isTrue);
      expect(cubit.state.hasChanges, isFalse);
      expect(isRegistrationEnabled(tester), isTrue);
      expect(isSaveEnabled(tester), isFalse);
    });

    testWidgets('confirmation submits other edited fields together', (
      tester,
    ) async {
      repository.onUpdate = (_) async => createSettings(
        instanceName: 'Travel Club',
        instanceDescription: 'Shared travel memories.',
        allowPublicRegistration: true,
      );

      await pumpPage(tester);

      await editName(tester, '  Travel Club  ');
      await editDescription(tester, 'Shared travel memories.');
      await toggleRegistration(tester);

      await tapSave(tester);

      expect(repository.updateCalls, 0);

      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 1);

      expect(repository.updateRequests.single.toJson(), {
        'instance_name': 'Travel Club',
        'instance_description': 'Shared travel memories.',
        'allow_public_registration': true,
      });

      expect(cubit.state.hasChanges, isFalse);
      expect(fieldValue(tester, nameField), 'Travel Club');
    });

    testWidgets('disabling registration does not require confirmation', (
      tester,
    ) async {
      original = createSettings(allowPublicRegistration: true);

      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: false);

      await pumpPage(tester);

      await toggleRegistration(tester);

      expect(cubit.state.requiresRegistrationConfirmation, isFalse);

      await tapSave(tester);

      expect(registrationDialog, findsNothing);
      expect(repository.updateCalls, 1);

      expect(repository.updateRequests.single.toJson(), {
        'allow_public_registration': false,
      });

      expect(isRegistrationEnabled(tester), isFalse);
      expect(cubit.state.hasChanges, isFalse);
    });

    testWidgets(
      'existing enabled registration needs no identity confirmation',
      (tester) async {
        original = createSettings(allowPublicRegistration: true);

        repository.onUpdate = (_) async => createSettings(
          instanceName: 'Travel Club',
          allowPublicRegistration: true,
        );

        await pumpPage(tester);

        await editName(tester, 'Travel Club');
        await tapSave(tester);

        expect(registrationDialog, findsNothing);
        expect(repository.updateCalls, 1);

        expect(repository.updateRequests.single.toJson(), {
          'instance_name': 'Travel Club',
        });

        expect(isRegistrationEnabled(tester), isTrue);
        expect(cubit.state.hasChanges, isFalse);
      },
    );

    testWidgets('reverting registration removes the pending change', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);

      expect(cubit.state.hasChanges, isTrue);

      await toggleRegistration(tester);

      expectOriginalDraft(tester);
      expect(cubit.state.requiresRegistrationConfirmation, isFalse);
      expect(repository.updateCalls, 0);
    });

    testWidgets('editing is disabled while confirmation is visible', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);

      expect(tester.widget<TextField>(nameField).enabled, isFalse);
      expect(tester.widget<TextField>(descriptionField).enabled, isFalse);
      expect(canEditRegistration(tester), isFalse);

      await tapDialogAction(tester, registrationCancelButton);

      expect(tester.widget<TextField>(nameField).enabled, isTrue);
      expect(tester.widget<TextField>(descriptionField).enabled, isTrue);
      expect(canEditRegistration(tester), isTrue);
    });

    testWidgets('save and discard are disabled during confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);
      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);

      await tapDialogAction(tester, registrationCancelButton);

      expect(isSaveEnabled(tester), isTrue);
      expect(isDiscardEnabled(tester), isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('failed registration update requires confirmation again', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);
      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 1);
      expect(cubit.state.hasSaveFailure, isTrue);
      expect(cubit.state.requiresRegistrationConfirmation, isTrue);
      expect(find.byKey(saveFailureKey), findsOneWidget);

      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: true);

      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);
      expect(repository.updateCalls, 1);

      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 2);
      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.settings?.allowPublicRegistration, isTrue);
    });

    testWidgets('changed draft invalidates pending confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      final confirmedDraft = cubit.state.draft;

      cubit.updateName('Changed externally');

      await tester.pumpAndSettle();

      expect(cubit.state.draft, isNot(same(confirmedDraft)));

      expect(registrationConfirmButton, findsNothing);

      expect(repository.updateCalls, 0);
      expect(registrationDialog, findsNothing);
      expect(cubit.state.hasChanges, isTrue);
      expect(fieldValue(tester, nameField), 'Changed externally');
      expect(isSaveEnabled(tester), isTrue);
    });

    testWidgets(
      'changed snapshot automatically dismisses pending confirmation',
      (tester) async {
        await pumpPage(tester);

        await toggleRegistration(tester);
        await tapSave(tester);

        expect(registrationDialog, findsOneWidget);

        final previousSettings = cubit.state.settings;

        final staleConfirm = tester
            .widget<FilledButton>(registrationConfirmButton)
            .onPressed!;

        repository.onGet = () async =>
            createSettings(instanceName: 'Updated instance');

        cubit.clear();
        await cubit.loadSettings();

        await tester.pumpAndSettle();

        expect(cubit.state.settings, isNot(same(previousSettings)));
        expect(fieldValue(tester, nameField), 'Updated instance');

        expect(registrationDialog, findsNothing);
        expect(registrationConfirmButton, findsNothing);

        staleConfirm();

        await tester.pumpAndSettle();

        expectSettingsPageVisible();

        expect(fieldValue(tester, nameField), 'Updated instance');
        expect(repository.getCalls, 2);
        expect(repository.updateCalls, 0);
        expect(cubit.state.hasChanges, isFalse);
        expect(isRegistrationEnabled(tester), isFalse);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'cleared settings automatically dismiss registration confirmation',
      (tester) async {
        await pumpPage(tester);

        await toggleRegistration(tester);
        await tapSave(tester);

        expect(registrationDialog, findsOneWidget);
        expect(repository.updateCalls, 0);

        final staleConfirm = tester
            .widget<FilledButton>(registrationConfirmButton)
            .onPressed!;

        final staleCancel = tester
            .widget<TextButton>(registrationCancelButton)
            .onPressed!;

        cubit.clear();

        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        await flushDialogRemoval(tester);

        expectNoEditableSettings();

        expect(registrationDialog, findsNothing);
        expect(registrationConfirmButton, findsNothing);
        expect(registrationCancelButton, findsNothing);

        expectSettingsPageVisible();

        // Retained callbacks must not affect the current route.
        staleConfirm();
        staleCancel();

        await tester.pump();

        expectSettingsPageVisible();
        expectNoEditableSettings();

        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 0);

        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('closed Cubit prevents confirmed submission', (tester) async {
      await pumpPage(tester);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);
      expect(repository.updateCalls, 0);

      await tester.runAsync(() async {
        await cubit.close().timeout(const Duration(seconds: 5));
      });

      expect(cubit.isClosed, isTrue);

      await tester.pump();

      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 0);
      expect(registrationDialog, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('registration confirmation uses Cupertino on iOS', (
      tester,
    ) async {
      await pumpPage(tester, platform: TargetPlatform.iOS);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);

      final confirmAction = tester.widget<CupertinoDialogAction>(
        registrationConfirmButton,
      );

      expect(confirmAction.isDestructiveAction, isFalse);

      await tapDialogAction(tester, registrationCancelButton);

      expect(repository.updateCalls, 0);
    });

    testWidgets('registration confirmation uses Material on Android', (
      tester,
    ) async {
      await pumpPage(tester, platform: TargetPlatform.android);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(CupertinoAlertDialog), findsNothing);

      expect(
        tester.widget<FilledButton>(registrationConfirmButton).onPressed,
        isNotNull,
      );

      await tapDialogAction(tester, registrationCancelButton);

      expect(repository.updateCalls, 0);
    });
  });
  group('InstanceSettingsPage - Discard changes', () {
    testWidgets('discard is disabled without changes', (tester) async {
      await pumpPage(tester);

      expect(isDiscardEnabled(tester), isFalse);

      await tester.tap(discardButton);
      await tester.pumpAndSettle();

      expect(discardDialog, findsNothing);
      expect(repository.updateCalls, 0);
    });

    testWidgets('discarding changes requires confirmation', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapDiscard(tester);

      expect(discardDialog, findsOneWidget);
      expect(discardConfirmButton, findsOneWidget);
      expect(discardCancelButton, findsOneWidget);

      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      expect(cubit.state.hasChanges, isTrue);
      expect(cubit.state.draft?.instanceName, 'Travel Club');
    });

    testWidgets('cancelling discard preserves all changes', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardCancelButton);

      expect(discardDialog, findsNothing);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');
      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
      expect(isSaveEnabled(tester), isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('dismissing discard preserves all changes', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await tapDiscard(tester);
      await systemBack(tester);

      expect(discardDialog, findsNothing);
      expectSettingsPageVisible();

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');
      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
    });

    testWidgets('confirming discard restores the original name', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expectOriginalDraft(tester);
    });

    testWidgets('confirming discard restores the original description', (
      tester,
    ) async {
      await pumpPage(tester);

      await editDescription(tester, 'New description');

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expectOriginalDraft(tester);
    });

    testWidgets('confirming discard restores the registration policy', (
      tester,
    ) async {
      await pumpPage(tester);

      await toggleRegistration(tester);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expectOriginalDraft(tester);
      expect(cubit.state.requiresRegistrationConfirmation, isFalse);
    });

    testWidgets('discard restores all fields together', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expectOriginalDraft(tester);
      expect(cubit.state.settings, same(original));
      expectSettingsPageVisible();
    });

    testWidgets('discard does not perform network requests', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await toggleRegistration(tester);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectOriginalDraft(tester);
    });

    testWidgets('discard clears validation errors', (tester) async {
      await pumpPage(tester);

      await editName(tester, '');

      expect(cubit.state.draft?.nameError, isNotNull);
      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isTrue);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expect(cubit.state.draft?.nameError, isNull);
      expect(cubit.state.isValid, isTrue);
      expectOriginalDraft(tester);
    });

    testWidgets('discard clears recoverable save failures', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);
      expect(find.byKey(saveFailureKey), findsOneWidget);

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expect(cubit.state.hasSaveFailure, isFalse);
      expect(cubit.state.administrationFailure, isNull);
      expect(find.byKey(saveFailureKey), findsNothing);
      expect(repository.updateCalls, 1);
      expectOriginalDraft(tester);
    });

    testWidgets('changed draft invalidates discard confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapDiscard(tester);

      cubit.updateDescription('Changed externally');

      await tester.pumpAndSettle();

      expect(discardConfirmButton, findsNothing);

      expect(discardDialog, findsNothing);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'Changed externally');
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('cleared settings automatically dismiss discard confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapDiscard(tester);

      expect(discardDialog, findsOneWidget);
      expect(cubit.state.hasChanges, isTrue);

      final staleConfirm = tester
          .widget<FilledButton>(discardConfirmButton)
          .onPressed!;

      final staleCancel = tester
          .widget<TextButton>(discardCancelButton)
          .onPressed!;

      cubit.clear();

      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);

      await flushDialogRemoval(tester);

      expectNoEditableSettings();

      expect(discardDialog, findsNothing);
      expect(discardConfirmButton, findsNothing);
      expect(discardCancelButton, findsNothing);

      expectSettingsPageVisible();

      staleConfirm();
      staleCancel();

      await tester.pump();

      expectSettingsPageVisible();
      expectNoEditableSettings();

      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);

      expect(tester.takeException(), isNull);
    });

    testWidgets('discard confirmation is destructive on iOS', (tester) async {
      await pumpPage(tester, platform: TargetPlatform.iOS);

      await editName(tester, 'Travel Club');
      await tapDiscard(tester);

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);

      final confirmAction = tester.widget<CupertinoDialogAction>(
        discardConfirmButton,
      );

      final cancelAction = tester.widget<CupertinoDialogAction>(
        discardCancelButton,
      );

      expect(confirmAction.isDestructiveAction, isTrue);
      expect(cancelAction.isDestructiveAction, isFalse);

      await tapDialogAction(tester, discardCancelButton);

      expect(cubit.state.hasChanges, isTrue);
    });
  });
  group('InstanceSettingsPage - Unsaved changes and navigation', () {
    testWidgets('back navigation succeeds without changes', (tester) async {
      await pumpPage(tester);

      await tapBack(tester);

      expectSettingsPageClosed();
      expect(leaveDialog, findsNothing);
      expect(repository.updateCalls, 0);
    });

    testWidgets('AppBar back requires confirmation with unsaved changes', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      expect(leaveDialog, findsOneWidget);
      expect(leaveConfirmButton, findsOneWidget);
      expect(leaveCancelButton, findsOneWidget);

      expect(find.text('Discard unsaved changes?'), findsOneWidget);
      expectSettingsPageVisible();
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('system back requires confirmation with unsaved changes', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await systemBack(tester);

      expect(leaveDialog, findsOneWidget);
      expectSettingsPageVisible();
      expect(repository.updateCalls, 0);
    });

    testWidgets('cancelling navigation preserves the draft', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await tapBack(tester);
      await tapDialogAction(tester, leaveCancelButton);

      expect(leaveDialog, findsNothing);
      expectSettingsPageVisible();

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');
      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('dismissing navigation confirmation preserves the draft', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      await systemBack(tester);

      expect(leaveDialog, findsNothing);
      expectSettingsPageVisible();

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('confirming navigation leaves the page', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      await tapDialogAction(tester, leaveConfirmButton);

      expectSettingsPageClosed();
      expect(leaveDialog, findsNothing);
    });

    testWidgets('leaving with unsaved changes does not save', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await tapBack(tester);
      await tapDialogAction(tester, leaveConfirmButton);

      expectSettingsPageClosed();
      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expect(cubit.state.settings, same(original));
    });

    testWidgets('invalid unsaved changes still require confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, '');

      expect(cubit.state.isValid, isFalse);
      expect(cubit.state.hasChanges, isTrue);
      expect(isSaveEnabled(tester), isFalse);

      await tapBack(tester);

      expect(leaveDialog, findsOneWidget);

      await tapDialogAction(tester, leaveCancelButton);

      expectSettingsPageVisible();
      expect(fieldValue(tester, nameField), isEmpty);
      expect(cubit.state.isValid, isFalse);
    });

    testWidgets('normalization-only changes need no confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, '  ${original.instanceName}  ');

      expect(cubit.state.hasChanges, isFalse);

      await tapBack(tester);

      expectSettingsPageClosed();
      expect(leaveDialog, findsNothing);
      expect(repository.updateCalls, 0);
    });

    testWidgets('AppBar back is disabled during saving', (tester) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);

      expect(backButton, findsOneWidget);

      expect(tester.widget<IconButton>(backButton).onPressed, isNull);

      await tester.tap(backButton);
      await tester.pump();

      expectSettingsPageVisible();
      expect(leaveDialog, findsNothing);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(cubit.state.isReady, isTrue);
    });

    testWidgets('system back is blocked during saving', (tester) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);

      await tester.binding.handlePopRoute();
      await tester.pump();

      expectSettingsPageVisible();
      expect(leaveDialog, findsNothing);
      expect(cubit.state.isSaving, isTrue);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(cubit.state.isReady, isTrue);
      expectSettingsPageVisible();
    });

    testWidgets('navigation is allowed after a successful save', (
      tester,
    ) async {
      repository.onUpdate = (_) async =>
          createSettings(instanceName: 'Travel Club');

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasChanges, isFalse);

      await tapBack(tester);

      expectSettingsPageClosed();
      expect(leaveDialog, findsNothing);
      expect(repository.updateCalls, 1);
    });

    testWidgets('failed save preserves the navigation guard', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);
      expect(cubit.state.hasChanges, isTrue);

      await tapBack(tester);

      expect(leaveDialog, findsOneWidget);

      await tapDialogAction(tester, leaveCancelButton);

      expectSettingsPageVisible();
      expect(cubit.state.hasSaveFailure, isTrue);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(repository.updateCalls, 1);
    });

    testWidgets('changed draft invalidates navigation confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      cubit.updateDescription('Changed externally');

      await tester.pumpAndSettle();

      expect(leaveConfirmButton, findsNothing);

      expectSettingsPageVisible();
      expect(leaveDialog, findsNothing);
      expect(cubit.state.hasChanges, isTrue);
      expect(fieldValue(tester, descriptionField), 'Changed externally');
      expect(repository.updateCalls, 0);
    });

    testWidgets(
      'cleared settings automatically dismiss navigation confirmation',
      (tester) async {
        await pumpPage(tester);

        await editName(tester, 'Travel Club');
        await tapBack(tester);

        expect(leaveDialog, findsOneWidget);
        expect(cubit.state.hasChanges, isTrue);

        final staleConfirm = tester
            .widget<FilledButton>(leaveConfirmButton)
            .onPressed!;

        final staleCancel = tester
            .widget<TextButton>(leaveCancelButton)
            .onPressed!;

        cubit.clear();

        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        await flushDialogRemoval(tester);

        expectNoEditableSettings();

        expect(leaveDialog, findsNothing);
        expect(leaveConfirmButton, findsNothing);
        expect(leaveCancelButton, findsNothing);

        expectSettingsPageVisible();

        // A previous confirmation must not navigate away
        // from the current page.
        staleConfirm();
        staleCancel();

        await tester.pump();

        expectSettingsPageVisible();
        expectNoEditableSettings();

        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 0);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('repeated back requests do not create duplicate dialogs', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');

      expect(backButton, findsOneWidget);

      final backAction = tester.widget<IconButton>(backButton).onPressed!;

      backAction();
      backAction();
      backAction();

      await tester.pumpAndSettle();

      expect(leaveDialog, findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);

      await tapDialogAction(tester, leaveCancelButton);

      expect(leaveDialog, findsNothing);
      expectSettingsPageVisible();
      expect(repository.updateCalls, 0);
    });

    testWidgets('cancelling navigation restores editing', (tester) async {
      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      expect(tester.widget<TextField>(nameField).enabled, isFalse);
      expect(tester.widget<TextField>(descriptionField).enabled, isFalse);
      expect(canEditRegistration(tester), isFalse);
      expect(isSaveEnabled(tester), isFalse);
      expect(isDiscardEnabled(tester), isFalse);

      await tapDialogAction(tester, leaveCancelButton);

      expect(tester.widget<TextField>(nameField).enabled, isTrue);
      expect(tester.widget<TextField>(descriptionField).enabled, isTrue);
      expect(canEditRegistration(tester), isTrue);
      expect(isSaveEnabled(tester), isTrue);
      expect(isDiscardEnabled(tester), isTrue);

      await editName(tester, 'Another name');

      expect(cubit.state.draft?.instanceName, 'Another name');
    });

    testWidgets('confirmed navigation works on iOS', (tester) async {
      await pumpPage(tester, platform: TargetPlatform.iOS);

      await editName(tester, 'Travel Club');
      await tapBack(tester);

      expect(find.byType(CupertinoAlertDialog), findsOneWidget);

      final confirmAction = tester.widget<CupertinoDialogAction>(
        leaveConfirmButton,
      );

      expect(confirmAction.isDestructiveAction, isTrue);

      await tapDialogAction(tester, leaveConfirmButton);

      expectSettingsPageClosed();
      expect(repository.updateCalls, 0);
    });
  });
  group('InstanceSettingsPage - Responsive layout', () {
    const viewports = <String, Size>{
      'small mobile': Size(320, 568),
      'compact mobile': Size(360, 640),
      'standard mobile': Size(390, 844),
      'large mobile': Size(430, 932),
      'mobile landscape': Size(844, 390),
      'tablet portrait': Size(768, 1024),
      'tablet landscape': Size(1024, 768),
      'desktop': Size(1440, 900),
      'wide desktop': Size(1920, 1080),
    };

    for (final entry in viewports.entries) {
      testWidgets('renders correctly on ${entry.key}', (tester) async {
        await pumpPage(tester, viewport: entry.value);

        expectSettingsPageVisible();
        expectNoLayoutExceptions(tester);

        await expectReachable(tester, nameField);
        await expectReachable(tester, descriptionField);
        await expectReachable(tester, registrationControl);
        await expectReachable(tester, find.byKey(updatedAtKey));
        await expectReachable(tester, saveButton);
        await expectReachable(tester, discardButton);

        expectOriginalDraft(tester);
        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 0);
      });
    }

    testWidgets('constrains the form width on desktop', (tester) async {
      await pumpPage(tester, viewport: const Size(1920, 1080));

      expect(tester.getSize(nameField).width, lessThanOrEqualTo(640));

      expect(tester.getSize(descriptionField).width, lessThanOrEqualTo(640));

      expect(tester.getSize(registrationSwitch).width, lessThanOrEqualTo(640));

      expectNoLayoutExceptions(tester);
    });

    testWidgets('centers the form horizontally on desktop', (tester) async {
      await pumpPage(tester, viewport: const Size(1440, 900));

      expect(tester.getCenter(nameField).dx, closeTo(720, 1));

      expect(tester.getCenter(descriptionField).dx, closeTo(720, 1));

      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves edits when resizing the viewport', (tester) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      await resizeViewport(tester, const Size(1440, 900));

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');

      expect(isRegistrationEnabled(tester), isTrue);
      expect(cubit.state.hasChanges, isTrue);
      expect(isSaveEnabled(tester), isTrue);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves edits when rotating to landscape', (tester) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editName(tester, 'Travel Club');

      await resizeViewport(tester, const Size(844, 390));

      await expectReachable(tester, nameField);
      await expectReachable(tester, saveButton);

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.getCalls, 1);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('allows editing and saving on a small mobile', (tester) async {
      repository.onUpdate = (_) async =>
          createSettings(instanceName: 'Travel Club');

      await pumpPage(tester, viewport: const Size(320, 568));

      await editName(tester, 'Travel Club');

      expect(isSaveEnabled(tester), isTrue);

      await tapSave(tester);

      expect(repository.updateCalls, 1);
      expect(cubit.state.hasChanges, isFalse);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expectNoLayoutExceptions(tester);
    });

    testWidgets('allows registration confirmation on a small mobile', (
      tester,
    ) async {
      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: true);

      await pumpPage(tester, viewport: const Size(320, 568));

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);
      expectNoLayoutExceptions(tester);

      await tapDialogAction(tester, registrationConfirmButton);

      expect(repository.updateCalls, 1);
      expect(cubit.state.hasChanges, isFalse);
      expectNoLayoutExceptions(tester);
    });
  });
  group('InstanceSettingsPage - Theming', () {
    for (final brightness in Brightness.values) {
      testWidgets('renders and edits in ${brightness.name} mode', (
        tester,
      ) async {
        await pumpPage(
          tester,
          brightness: brightness,
          viewport: const Size(390, 844),
        );

        final context = tester.element(nameField);

        expect(Theme.of(context).brightness, brightness);

        expectOriginalDraft(tester);

        await editName(tester, 'Travel Club');
        await editDescription(tester, 'New description');

        expect(isSaveEnabled(tester), isTrue);
        expect(cubit.state.hasChanges, isTrue);
        expectNoLayoutExceptions(tester);
      });

      testWidgets('renders validation errors in ${brightness.name} mode', (
        tester,
      ) async {
        await pumpPage(
          tester,
          brightness: brightness,
          viewport: const Size(390, 844),
        );

        await editName(tester, '');

        expect(
          tester.widget<TextField>(nameField).decoration?.errorText,
          isNotNull,
        );

        expect(isSaveEnabled(tester), isFalse);
        expect(isDiscardEnabled(tester), isTrue);
        expectNoLayoutExceptions(tester);
      });

      testWidgets('renders save failures in ${brightness.name} mode', (
        tester,
      ) async {
        repository.onUpdate = (_) async {
          throw const AdministrationException(
            AdministrationFailure.unavailable,
          );
        };

        await pumpPage(
          tester,
          brightness: brightness,
          viewport: const Size(390, 844),
        );

        await editName(tester, 'Travel Club');
        await tapSave(tester);

        expect(find.byKey(saveFailureKey), findsOneWidget);
        expect(cubit.state.hasSaveFailure, isTrue);
        expect(isSaveEnabled(tester), isTrue);
        expectNoLayoutExceptions(tester);
      });

      testWidgets('renders confirmation in ${brightness.name} mode', (
        tester,
      ) async {
        await pumpPage(
          tester,
          brightness: brightness,
          viewport: const Size(390, 844),
        );

        await toggleRegistration(tester);
        await tapSave(tester);

        expect(registrationDialog, findsOneWidget);
        expectNoLayoutExceptions(tester);

        await tapDialogAction(tester, registrationCancelButton);

        expect(cubit.state.hasChanges, isTrue);
        expect(repository.updateCalls, 0);
        expectNoLayoutExceptions(tester);
      });
    }
  });
  group('InstanceSettingsPage - Text scaling', () {
    const textScales = <double>[1.0, 1.3, 1.5, 2.0];

    for (final scale in textScales) {
      testWidgets('supports ${scale * 100}% text scaling', (tester) async {
        await pumpPage(
          tester,
          viewport: const Size(390, 844),
          textScale: scale,
        );

        expectNoLayoutExceptions(tester);

        await expectReachable(tester, nameField);
        await expectReachable(tester, descriptionField);
        await expectReachable(tester, registrationControl);
        await expectReachable(tester, saveButton);
        await expectReachable(tester, discardButton);

        await editName(tester, 'Travel Club');

        await expectReachable(tester, saveButton);

        expect(isSaveEnabled(tester), isTrue);
        expectNoLayoutExceptions(tester);
      });
    }

    testWidgets('supports 200% text scaling on a small mobile', (tester) async {
      await pumpPage(tester, viewport: const Size(320, 568), textScale: 2.0);

      await expectReachable(tester, nameField);
      await expectReachable(tester, descriptionField);
      await expectReachable(tester, registrationControl);
      await expectReachable(tester, saveButton);
      await expectReachable(tester, discardButton);

      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports validation errors at 200% text scaling', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(320, 568), textScale: 2.0);

      await editName(tester, '');

      expect(cubit.state.isValid, isFalse);

      await expectReachable(tester, saveButton);
      expect(isSaveEnabled(tester), isFalse);

      await expectReachable(tester, discardButton);
      expect(isDiscardEnabled(tester), isTrue);

      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports save failures at 200% text scaling', (tester) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester, viewport: const Size(320, 568), textScale: 2.0);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);

      await expectReachable(tester, find.text('Unable to save changes'));

      expect(find.byKey(saveFailureKey), findsOneWidget);

      await expectReachable(tester, saveButton);
      expect(isSaveEnabled(tester), isTrue);

      await expectReachable(tester, discardButton);
      expect(isDiscardEnabled(tester), isTrue);

      expect(repository.updateCalls, 1);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports confirmation at 200% text scaling', (tester) async {
      await pumpPage(tester, viewport: const Size(390, 844), textScale: 2.0);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);

      await expectReachable(tester, registrationConfirmButton);

      await expectReachable(tester, registrationCancelButton);

      await tapDialogAction(tester, registrationCancelButton);

      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });
  });
  group('InstanceSettingsPage - Keyboard layout', () {
    testWidgets('renders with the keyboard visible', (tester) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 320);

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(cubit.state.hasChanges, isTrue);
      expectNoLayoutExceptions(tester);

      await setKeyboardHeight(tester, 0);

      expectNoLayoutExceptions(tester);
    });

    testWidgets('keeps the description reachable with the keyboard visible', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editDescription(tester, 'New description');
      await setKeyboardHeight(tester, 320);

      await expectReachable(tester, descriptionField);

      expect(fieldValue(tester, descriptionField), 'New description');

      await setKeyboardHeight(tester, 0);

      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves edits when opening and closing the keyboard', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');

      await setKeyboardHeight(tester, 320);
      await setKeyboardHeight(tester, 0);
      await setKeyboardHeight(tester, 320);
      await setKeyboardHeight(tester, 0);

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');

      expect(cubit.state.hasChanges, isTrue);
      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports the keyboard on a small mobile', (tester) async {
      await pumpPage(tester, viewport: const Size(320, 568));

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 260);

      expectNoLayoutExceptions(tester);

      await setKeyboardHeight(tester, 0);

      expect(isSaveEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports keyboard and large text together', (tester) async {
      await pumpPage(tester, viewport: const Size(320, 568), textScale: 2.0);

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 260);

      expectNoLayoutExceptions(tester);

      await setKeyboardHeight(tester, 0);

      await expectReachable(tester, nameField);

      expect(fieldValue(tester, nameField), 'Travel Club');

      await expectReachable(tester, saveButton);

      expect(isSaveEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports keyboard in landscape orientation', (tester) async {
      await pumpPage(tester, viewport: const Size(844, 390));

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 220);

      expectNoLayoutExceptions(tester);

      await setKeyboardHeight(tester, 0);

      await expectReachable(tester, saveButton);

      expect(isSaveEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('supports keyboard with an existing save failure', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester, viewport: const Size(320, 568));

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);

      await tester.ensureVisible(nameField);
      await tester.tap(nameField);
      await tester.pumpAndSettle();

      await setKeyboardHeight(tester, 260);

      expect(cubit.state.hasSaveFailure, isTrue);
      expectNoLayoutExceptions(tester);

      await setKeyboardHeight(tester, 0);

      await expectReachable(tester, saveButton);

      expect(isSaveEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });
    testWidgets('actions remain reachable with a constrained viewport', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(320, 568));

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 260);

      await expectReachable(tester, saveButton);
      await expectReachable(tester, discardButton);

      expect(isSaveEnabled(tester), isTrue);
      expect(isDiscardEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('save failure remains reachable with the keyboard visible', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester, viewport: const Size(320, 568));

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);

      await setKeyboardHeight(tester, 260);

      await expectReachable(tester, find.text('Unable to save changes'));

      await expectReachable(tester, saveButton);
      await expectReachable(tester, discardButton);

      expect(cubit.state.hasSaveFailure, isTrue);
      expect(repository.updateCalls, 1);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves the draft when switching action layouts', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await toggleRegistration(tester);

      final draft = cubit.state.draft;

      await setKeyboardHeight(tester, 400);

      await expectReachable(tester, nameField);
      await expectReachable(tester, registrationControl);
      await expectReachable(tester, saveButton);

      expect(cubit.state.draft, same(draft));

      await setKeyboardHeight(tester, 0);

      expect(cubit.state.draft, same(draft));
      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(fieldValue(tester, descriptionField), 'New description');

      expect(isRegistrationEnabled(tester), isTrue);
      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('actions remain reachable in landscape with the keyboard', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(844, 390));

      await editName(tester, 'Travel Club');
      await setKeyboardHeight(tester, 220);

      await expectReachable(tester, saveButton);
      await expectReachable(tester, discardButton);

      expect(isSaveEnabled(tester), isTrue);
      expectNoLayoutExceptions(tester);
    });
  });
  group('InstanceSettingsPage - Controller lifecycle', () {
    testWidgets('preserves controller identity when editing the name', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(nameController.text, 'Travel Club');
      expect(descriptionController.text, original.instanceDescription);
    });

    testWidgets('preserves controller identity when editing the description', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await editDescription(tester, 'New travel memories');

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(nameController.text, original.instanceName);
      expect(descriptionController.text, 'New travel memories');
    });

    testWidgets('preserves controllers when changing registration policy', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await toggleRegistration(tester);

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(nameController.text, original.instanceName);
      expect(descriptionController.text, original.instanceDescription);
    });

    testWidgets('preserves controllers during validation errors', (
      tester,
    ) async {
      await pumpPage(tester);

      final controller = fieldController(tester, nameField);

      await editName(tester, '');

      expect(cubit.state.isValid, isFalse);
      expect(fieldController(tester, nameField), same(controller));

      await editName(tester, 'Travel Club');

      expect(cubit.state.isValid, isTrue);
      expect(fieldController(tester, nameField), same(controller));
      expect(controller.text, 'Travel Club');
    });

    testWidgets('preserves controllers during registration confirmation', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await toggleRegistration(tester);
      await tapSave(tester);

      expect(registrationDialog, findsOneWidget);

      await tapDialogAction(tester, registrationCancelButton);

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(repository.updateCalls, 0);
    });

    testWidgets('preserves controllers after a successful save', (
      tester,
    ) async {
      repository.onUpdate = (_) async => createSettings(
        instanceName: 'Travel Club',
        instanceDescription: 'New description',
      );

      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await tapSave(tester);

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(nameController.text, 'Travel Club');
      expect(descriptionController.text, 'New description');
      expect(cubit.state.hasChanges, isFalse);
      expect(repository.updateCalls, 1);
    });

    testWidgets('preserves controllers after a recoverable save failure', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');
      await tapSave(tester);

      expect(cubit.state.hasSaveFailure, isTrue);

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expect(nameController.text, 'Travel Club');
      expect(descriptionController.text, 'New description');
    });

    testWidgets('preserves controllers when discarding changes', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');
      await editDescription(tester, 'New description');

      await tapDiscard(tester);
      await tapDialogAction(tester, discardConfirmButton);

      expect(fieldController(tester, nameField), same(nameController));

      expect(
        fieldController(tester, descriptionField),
        same(descriptionController),
      );

      expectOriginalDraft(tester);
      expect(repository.updateCalls, 0);
    });
  });
  group('InstanceSettingsPage - Text editing lifecycle', () {
    testWidgets('preserves the name cursor during draft updates', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection.collapsed(offset: 3),
      );

      await updateEditingValue(tester, nameField, value);

      expect(fieldController(tester, nameField).value, value);
      expect(cubit.state.draft!.instanceName, 'Travel Club');
    });

    testWidgets('preserves the description cursor during draft updates', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Our travel memories',
        selection: TextSelection.collapsed(offset: 5),
      );

      await updateEditingValue(tester, descriptionField, value);

      expect(fieldController(tester, descriptionField).value, value);

      expect(cubit.state.draft!.instanceDescription, 'Our travel memories');
    });

    testWidgets('preserves a non-collapsed name selection', (tester) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection(baseOffset: 0, extentOffset: 6),
      );

      await updateEditingValue(tester, nameField, value);

      expect(fieldController(tester, nameField).value, value);
    });

    testWidgets('preserves a non-collapsed description selection', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Our travel memories',
        selection: TextSelection(baseOffset: 4, extentOffset: 10),
      );

      await updateEditingValue(tester, descriptionField, value);

      expect(fieldController(tester, descriptionField).value, value);
    });

    testWidgets('preserves active name composition during draft updates', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 0, end: 6),
      );

      await updateEditingValue(tester, nameField, value);

      expect(fieldController(tester, nameField).value, value);
      expect(cubit.state.draft!.instanceName, 'Travel Club');
    });

    testWidgets('preserves active description composition', (tester) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel memories',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 0, end: 6),
      );

      await updateEditingValue(tester, descriptionField, value);

      expect(fieldController(tester, descriptionField).value, value);
    });

    testWidgets('preserves name editing state when another field changes', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection(baseOffset: 0, extentOffset: 6),
        composing: TextRange(start: 0, end: 6),
      );

      await updateEditingValue(tester, nameField, value);

      cubit.updateDescription('Updated description');

      await tester.pumpAndSettle();

      expect(fieldController(tester, nameField).value, value);

      expect(fieldValue(tester, descriptionField), 'Updated description');
    });

    testWidgets('preserves editing state when registration policy changes', (
      tester,
    ) async {
      await pumpPage(tester);

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection.collapsed(offset: 4),
      );

      await updateEditingValue(tester, nameField, value);

      cubit.updatePublicRegistration(true);

      await tester.pumpAndSettle();

      expect(fieldController(tester, nameField).value, value);
      expect(isRegistrationEnabled(tester), isTrue);
    });

    testWidgets('synchronizes an externally updated name', (tester) async {
      await pumpPage(tester);

      final controller = fieldController(tester, nameField);

      cubit.updateName('External name');

      await tester.pumpAndSettle();

      expect(controller.text, 'External name');

      expect(controller.selection, const TextSelection.collapsed(offset: 13));

      expect(controller.value.composing, TextRange.empty);
    });

    testWidgets('synchronizes an externally updated description', (
      tester,
    ) async {
      await pumpPage(tester);

      final controller = fieldController(tester, descriptionField);

      cubit.updateDescription('External description');

      await tester.pumpAndSettle();

      expect(controller.text, 'External description');

      expect(
        controller.selection,
        TextSelection.collapsed(offset: controller.text.length),
      );

      expect(controller.value.composing, TextRange.empty);
    });

    testWidgets('synchronizes normalized values returned by the server', (
      tester,
    ) async {
      repository.onUpdate = (_) async => createSettings(
        instanceName: 'Travel Club',
        instanceDescription: 'Travel memories',
      );

      await pumpPage(tester);

      await editName(tester, '  Travel Club  ');
      await editDescription(tester, '  Travel memories  ');

      await tapSave(tester);

      final nameController = fieldController(tester, nameField);
      final descriptionController = fieldController(tester, descriptionField);

      expect(nameController.text, 'Travel Club');
      expect(descriptionController.text, 'Travel memories');

      expect(
        nameController.selection,
        TextSelection.collapsed(offset: nameController.text.length),
      );

      expect(
        descriptionController.selection,
        TextSelection.collapsed(offset: descriptionController.text.length),
      );

      expect(nameController.value.composing, TextRange.empty);
      expect(descriptionController.value.composing, TextRange.empty);

      expect(cubit.state.hasChanges, isFalse);
    });

    testWidgets('synchronizes a null description returned by the server', (
      tester,
    ) async {
      repository.onUpdate = (_) async =>
          createSettings(instanceDescription: null);

      await pumpPage(tester);

      await editDescription(tester, '   ');
      await tapSave(tester);

      final controller = fieldController(tester, descriptionField);

      expect(controller.text, isEmpty);

      expect(controller.selection, const TextSelection.collapsed(offset: 0));

      expect(controller.value.composing, TextRange.empty);
      expect(cubit.state.hasChanges, isFalse);
    });
  });
  group('InstanceSettingsPage - Focus lifecycle', () {
    testWidgets('preserves name focus while editing', (tester) async {
      await pumpPage(tester);

      await focusField(tester, nameField);
      await tester.enterText(nameField, 'Travel Club');
      await tester.pumpAndSettle();

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(fieldValue(tester, nameField), 'Travel Club');
    });

    testWidgets('preserves description focus while editing', (tester) async {
      await pumpPage(tester);

      await focusField(tester, descriptionField);
      await tester.enterText(descriptionField, 'New description');

      await tester.pumpAndSettle();

      expect(fieldHasFocus(tester, descriptionField), isTrue);
    });

    testWidgets('preserves focus during validation errors', (tester) async {
      await pumpPage(tester);

      await focusField(tester, nameField);

      await tester.enterText(nameField, '');
      await tester.pumpAndSettle();

      expect(cubit.state.isValid, isFalse);
      expect(fieldHasFocus(tester, nameField), isTrue);

      await tester.enterText(nameField, 'Travel Club');
      await tester.pumpAndSettle();

      expect(cubit.state.isValid, isTrue);
      expect(fieldHasFocus(tester, nameField), isTrue);
    });

    testWidgets('preserves name focus when opening the keyboard', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, nameField);

      await tester.enterText(nameField, 'Travel Club');
      await tester.pumpAndSettle();

      await setKeyboardHeight(tester, 320);

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves focus when switching to scrollable actions', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, nameField);

      await tester.enterText(nameField, 'Travel Club');
      await tester.pumpAndSettle();

      final controller = fieldController(tester, nameField);

      await setKeyboardHeight(tester, 450);

      expect(fieldController(tester, nameField), same(controller));
      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(controller.text, 'Travel Club');
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves description focus when switching action layouts', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, descriptionField);

      await tester.enterText(descriptionField, 'New description');

      await tester.pumpAndSettle();

      final controller = fieldController(tester, descriptionField);

      await setKeyboardHeight(tester, 450);

      expect(fieldController(tester, descriptionField), same(controller));

      expect(fieldHasFocus(tester, descriptionField), isTrue);
      expect(controller.text, 'New description');
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves focus when rotating to landscape', (tester) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, nameField);

      await tester.enterText(nameField, 'Travel Club');
      await tester.pumpAndSettle();

      await resizeViewport(tester, const Size(844, 390));

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(fieldValue(tester, nameField), 'Travel Club');
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves selection when switching action layouts', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection(baseOffset: 0, extentOffset: 6),
      );

      await updateEditingValue(tester, nameField, value);

      await setKeyboardHeight(tester, 450);

      expect(fieldController(tester, nameField).value, value);

      await setKeyboardHeight(tester, 0);

      expect(fieldController(tester, nameField).value, value);

      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves active composition when switching action layouts', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 0, end: 6),
      );

      await updateEditingValue(tester, nameField, value);

      await setKeyboardHeight(tester, 450);

      expect(fieldController(tester, nameField).value, value);

      expect(fieldHasFocus(tester, nameField), isTrue);
      expectNoLayoutExceptions(tester);
    });
  });
  group('InstanceSettingsPage - Concurrent interactions', () {
    testWidgets('repeated save callbacks submit only one update', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

      saveAction();
      saveAction();
      saveAction();

      await tester.pump();

      expect(repository.updateCalls, 1);
      expect(cubit.state.isSaving, isTrue);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(repository.updateCalls, 1);
      expect(cubit.state.hasChanges, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('repeated save callbacks open only one registration dialog', (
      tester,
    ) async {
      await pumpPage(tester);
      await toggleRegistration(tester);

      final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

      saveAction();
      saveAction();
      saveAction();

      await tester.pumpAndSettle();

      expect(registrationDialog, findsOneWidget);
      expect(repository.updateCalls, 0);

      await tapDialogAction(tester, registrationCancelButton);

      expect(registrationDialog, findsNothing);
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('repeated discard callbacks open only one dialog', (
      tester,
    ) async {
      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final discardAction = tester.widget<TextButton>(discardButton).onPressed!;

      discardAction();
      discardAction();
      discardAction();

      await tester.pumpAndSettle();

      expect(discardDialog, findsOneWidget);

      await tapDialogAction(tester, discardCancelButton);

      expect(discardDialog, findsNothing);
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    testWidgets('stale discard callback cannot discard a pending save', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final discardAction = tester.widget<TextButton>(discardButton).onPressed!;

      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);

      discardAction();

      await tester.pump();

      expect(discardDialog, findsNothing);
      expect(repository.updateCalls, 1);
      expect(cubit.state.draft!.instanceName, 'Travel Club');

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(cubit.state.hasChanges, isFalse);
      expect(repository.updateCalls, 1);
    });

    testWidgets(
      'stale save callback cannot submit during discard confirmation',
      (tester) async {
        await pumpPage(tester);
        await editName(tester, 'Travel Club');

        final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

        await tapDiscard(tester);

        expect(discardDialog, findsOneWidget);

        saveAction();

        await tester.pumpAndSettle();

        expect(repository.updateCalls, 0);
        expect(discardDialog, findsOneWidget);

        await tapDialogAction(tester, discardConfirmButton);

        expectOriginalDraft(tester);
        expect(repository.updateCalls, 0);
      },
    );

    testWidgets(
      'stale discard callback cannot interrupt registration confirmation',
      (tester) async {
        await pumpPage(tester);
        await toggleRegistration(tester);

        final discardAction = tester
            .widget<TextButton>(discardButton)
            .onPressed!;

        await tapSave(tester);

        expect(registrationDialog, findsOneWidget);

        discardAction();

        await tester.pumpAndSettle();

        expect(discardDialog, findsNothing);
        expect(registrationDialog, findsOneWidget);
        expect(repository.updateCalls, 0);

        await tapDialogAction(tester, registrationCancelButton);

        expect(cubit.state.hasChanges, isTrue);
      },
    );

    testWidgets('stale field callback cannot change a pending save', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final changeName = tester.widget<TextField>(nameField).onChanged!;

      await tapSave(tester, settle: false);

      changeName('Unexpected name');

      await tester.pump();

      expect(cubit.state.isSaving, isTrue);
      expect(cubit.state.draft!.instanceName, 'Travel Club');
      expect(repository.updateCalls, 1);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(cubit.state.hasChanges, isFalse);
    });

    testWidgets('stale registration callback cannot change a pending save', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final changeRegistration = tester
          .widget<SwitchListTile>(registrationSwitch)
          .onChanged!;

      await tapSave(tester, settle: false);

      changeRegistration(true);

      await tester.pump();

      expect(cubit.state.isSaving, isTrue);
      expect(cubit.state.draft!.allowPublicRegistration, isFalse);
      expect(repository.updateCalls, 1);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pumpAndSettle();

      expect(isRegistrationEnabled(tester), isFalse);
      expect(cubit.state.hasChanges, isFalse);
    });

    testWidgets(
      'shows only one success notification after repeated save callbacks',
      (tester) async {
        final pending = Completer<InstanceSettings>();

        repository.onUpdate = (_) => pending.future;

        await pumpPage(tester);
        await editName(tester, 'Travel Club');

        final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

        saveAction();
        saveAction();
        saveAction();

        await tester.pump();

        expect(repository.updateCalls, 1);

        pending.complete(createSettings(instanceName: 'Travel Club'));

        await tester.pumpAndSettle();

        expect(find.text('Instance settings saved.'), findsOneWidget);

        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        expect(find.text('Instance settings saved.'), findsNothing);

        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });
  group('InstanceSettingsPage - Adaptive layout lifecycle', () {
    testWidgets('preserves name focus node across layout transitions', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, nameField);

      final focusNode = editableField(tester, nameField).focusNode;

      await setKeyboardHeight(tester, 450);

      expect(editableField(tester, nameField).focusNode, same(focusNode));

      expect(focusNode.hasFocus, isTrue);

      await setKeyboardHeight(tester, 0);

      expect(editableField(tester, nameField).focusNode, same(focusNode));

      expect(focusNode.hasFocus, isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves description focus node across layout transitions', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, descriptionField);

      final focusNode = editableField(tester, descriptionField).focusNode;

      await setKeyboardHeight(tester, 450);

      expect(
        editableField(tester, descriptionField).focusNode,
        same(focusNode),
      );

      expect(focusNode.hasFocus, isTrue);

      await setKeyboardHeight(tester, 0);

      expect(
        editableField(tester, descriptionField).focusNode,
        same(focusNode),
      );

      expect(focusNode.hasFocus, isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves editable text state across layout transitions', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await focusField(tester, nameField);

      final editableFinder = find.descendant(
        of: nameField,
        matching: find.byType(EditableText),
      );

      final editableState = tester.state<EditableTextState>(editableFinder);

      await setKeyboardHeight(tester, 450);

      expect(
        tester.state<EditableTextState>(editableFinder),
        same(editableState),
      );

      await setKeyboardHeight(tester, 0);

      expect(
        tester.state<EditableTextState>(editableFinder),
        same(editableState),
      );

      expect(editableState.mounted, isTrue);
      expect(fieldHasFocus(tester, nameField), isTrue);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('continues name editing after switching action layouts', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await updateEditingValue(
        tester,
        nameField,
        const TextEditingValue(
          text: 'Travel',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );

      await setKeyboardHeight(tester, 450);

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Travel Club',
          selection: TextSelection.collapsed(offset: 11),
        ),
      );

      await tester.pumpAndSettle();

      expect(fieldValue(tester, nameField), 'Travel Club');
      expect(cubit.state.draft!.instanceName, 'Travel Club');

      await setKeyboardHeight(tester, 0);

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Travel Club Europe',
          selection: TextSelection.collapsed(offset: 18),
        ),
      );

      await tester.pumpAndSettle();

      expect(fieldValue(tester, nameField), 'Travel Club Europe');

      expect(cubit.state.draft!.instanceName, 'Travel Club Europe');

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('continues description editing after device rotation', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      await updateEditingValue(
        tester,
        descriptionField,
        const TextEditingValue(
          text: 'Travel',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );

      await resizeViewport(tester, const Size(844, 390));

      expect(fieldHasFocus(tester, descriptionField), isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);

      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'Travel memories',
          selection: TextSelection.collapsed(offset: 15),
        ),
      );

      await tester.pumpAndSettle();

      expect(fieldValue(tester, descriptionField), 'Travel memories');

      expect(cubit.state.draft!.instanceDescription, 'Travel memories');

      await resizeViewport(tester, const Size(390, 844));

      expect(fieldHasFocus(tester, descriptionField), isTrue);
      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expectNoLayoutExceptions(tester);
    });

    testWidgets('preserves editing state across repeated layout transitions', (
      tester,
    ) async {
      await pumpPage(tester, viewport: const Size(390, 844));

      const value = TextEditingValue(
        text: 'Travel Club',
        selection: TextSelection.collapsed(offset: 6),
        composing: TextRange(start: 0, end: 6),
      );

      await updateEditingValue(tester, nameField, value);

      final controller = fieldController(tester, nameField);

      final focusNode = editableField(tester, nameField).focusNode;

      final draft = cubit.state.draft;

      for (var index = 0; index < 3; index++) {
        await setKeyboardHeight(tester, 450);

        expect(fieldController(tester, nameField), same(controller));

        expect(editableField(tester, nameField).focusNode, same(focusNode));

        expect(controller.value, value);
        expect(focusNode.hasFocus, isTrue);
        expect(cubit.state.draft, same(draft));

        await setKeyboardHeight(tester, 0);

        expect(fieldController(tester, nameField), same(controller));

        expect(editableField(tester, nameField).focusNode, same(focusNode));

        expect(controller.value, value);
        expect(focusNode.hasFocus, isTrue);
        expect(cubit.state.draft, same(draft));
        expectNoLayoutExceptions(tester);
      }

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
    });
  });
  group('InstanceSettingsPage - Session invalidation', () {
    testWidgets('removes administrative data when the session is invalidated', (
      tester,
    ) async {
      await pumpPage(tester);

      expectOriginalDraft(tester);

      await invalidatePageSession(tester);

      expectAdministrativeDataCleared();

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes unsaved edits when the session is invalidated', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Private draft name');
      await editDescription(tester, 'Private draft description');
      await toggleRegistration(tester);

      expect(cubit.state.hasChanges, isTrue);

      await invalidatePageSession(tester);

      expectAdministrativeDataCleared();

      expect(find.text('Private draft name'), findsNothing);

      expect(find.text('Private draft description'), findsNothing);

      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes administrative data after privilege revocation', (
      tester,
    ) async {
      await pumpPage(tester);

      await demotePageAdministrator(tester);

      expectAdministrativeDataCleared();

      expect(authCubit.state.user?.isAdmin, isFalse);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes unsaved edits after privilege revocation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, 'Private draft name');
      await editDescription(tester, 'Private draft description');
      await toggleRegistration(tester);

      await demotePageAdministrator(tester);

      expectAdministrativeDataCleared();

      expect(find.text('Private draft name'), findsNothing);

      expect(find.text('Private draft description'), findsNothing);

      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes validation errors after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);

      await editName(tester, '');

      expect(cubit.state.isValid, isFalse);

      await invalidatePageSession(tester);

      expectAdministrativeDataCleared();

      expect(find.text('Instance name is required.'), findsNothing);

      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'removes recoverable save failures after session invalidation',
      (tester) async {
        repository.onUpdate = (_) async {
          throw const AdministrationException(
            AdministrationFailure.unavailable,
          );
        };

        await pumpPage(tester);

        await editName(tester, 'Travel Club');
        await tapSave(tester);

        expect(cubit.state.hasSaveFailure, isTrue);
        expect(find.byKey(saveFailureKey), findsOneWidget);

        await invalidatePageSession(tester);

        expectAdministrativeDataCleared();

        expect(find.text('Unable to save changes'), findsNothing);

        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('removes the focused editor after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);

      await focusField(tester, nameField);

      expect(fieldHasFocus(tester, nameField), isTrue);
      expect(tester.testTextInput.hasAnyClients, isTrue);

      await invalidatePageSession(tester);

      expectAdministrativeDataCleared();

      expect(tester.testTextInput.hasAnyClients, isFalse);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('removes the focused description after privilege revocation', (
      tester,
    ) async {
      await pumpPage(tester);

      await focusField(tester, descriptionField);

      expect(fieldHasFocus(tester, descriptionField), isTrue);

      await demotePageAdministrator(tester);

      expectAdministrativeDataCleared();

      expect(tester.testTextInput.hasAnyClients, isFalse);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });
  });
  group('InstanceSettingsPage - Invalidated pending operations', () {
    testWidgets('ignores a successful load after session invalidation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      await pumpPage(tester, settle: false);

      expect(cubit.state.isLoading, isTrue);

      await invalidatePageSession(tester);

      pending.complete(
        createSettings(
          instanceName: 'Stale instance name',
          instanceDescription: 'Stale instance description',
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(find.text('Stale instance name'), findsNothing);
      expect(find.text('Stale instance description'), findsNothing);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a failed load after session invalidation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      await pumpPage(tester, settle: false);

      await invalidatePageSession(tester);

      pending.completeError(
        const AdministrationException(AdministrationFailure.unavailable),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(find.text('Unable to load instance settings'), findsNothing);

      expect(find.byKey(retryKey), findsNothing);
      expect(repository.getCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a successful load after privilege revocation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      await pumpPage(tester, settle: false);

      await demotePageAdministrator(tester);

      pending.complete(createSettings(instanceName: 'Stale instance name'));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(find.text('Stale instance name'), findsNothing);
      expect(repository.getCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a successful save after session invalidation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);
      expect(repository.updateCalls, 1);

      await invalidatePageSession(tester);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(find.text('Travel Club'), findsNothing);
      expect(repository.updateCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores a successful save after privilege revocation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      expect(cubit.state.isSaving, isTrue);

      await demotePageAdministrator(tester);

      pending.complete(createSettings(instanceName: 'Travel Club'));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(repository.updateCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'ignores a recoverable save failure after session invalidation',
      (tester) async {
        final pending = Completer<InstanceSettings>();

        repository.onUpdate = (_) => pending.future;

        await pumpPage(tester);

        await editName(tester, 'Travel Club');
        await tapSave(tester, settle: false);

        await invalidatePageSession(tester);

        pending.completeError(
          const AdministrationException(AdministrationFailure.unavailable),
        );

        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expectAdministrativeDataCleared();

        expect(find.text('Unable to save changes'), findsNothing);

        expect(repository.updateCalls, 1);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('ignores a validation failure after session invalidation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      await invalidatePageSession(tester);

      pending.completeError(
        const InstanceSettingsException(InstanceSettingsFailure.validation),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(repository.updateCalls, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores unexpected save errors after privilege revocation', (
      tester,
    ) async {
      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      await pumpPage(tester);

      await editName(tester, 'Travel Club');
      await tapSave(tester, settle: false);

      await demotePageAdministrator(tester);

      pending.completeError(StateError('Sensitive internal error'));

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expectAdministrativeDataCleared();

      expect(find.textContaining('Sensitive internal error'), findsNothing);

      expect(repository.updateCalls, 1);
      expect(tester.takeException(), isNull);
    });
  });
  group('InstanceSettingsPage - Invalidated callbacks', () {
    testWidgets('rejects a stale save callback after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

      await invalidatePageSession(tester);

      saveAction();

      await tester.pump();

      expectAdministrativeDataCleared();
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects a stale discard callback after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);
      await editName(tester, 'Travel Club');

      final discardAction = tester.widget<TextButton>(discardButton).onPressed!;

      await invalidatePageSession(tester);

      discardAction();

      await tester.pump();

      expectAdministrativeDataCleared();
      expect(discardDialog, findsNothing);
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejects a stale name callback after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);

      final changeName = tester.widget<TextField>(nameField).onChanged!;

      await invalidatePageSession(tester);

      changeName('Stale name');

      await tester.pump();

      expectAdministrativeDataCleared();
      expect(repository.updateCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'rejects a stale description callback after privilege revocation',
      (tester) async {
        await pumpPage(tester);

        final changeDescription = tester
            .widget<TextField>(descriptionField)
            .onChanged!;

        await demotePageAdministrator(tester);

        changeDescription('Stale description');

        await tester.pump();

        expectAdministrativeDataCleared();
        expect(repository.updateCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rejects a stale registration callback after session invalidation',
      (tester) async {
        await pumpPage(tester);

        final changeRegistration = tester
            .widget<SwitchListTile>(registrationSwitch)
            .onChanged!;

        await invalidatePageSession(tester);

        changeRegistration(true);

        await tester.pump();

        expectAdministrativeDataCleared();
        expect(repository.updateCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'rejects a stale registration save after privilege revocation',
      (tester) async {
        await pumpPage(tester);
        await toggleRegistration(tester);

        final saveAction = tester.widget<FilledButton>(saveButton).onPressed!;

        await demotePageAdministrator(tester);

        saveAction();

        await tester.pump();

        expectAdministrativeDataCleared();
        expect(registrationDialog, findsNothing);
        expect(repository.updateCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );
  });
  group('InstanceSettingsPage - Editor disposal', () {
    testWidgets('disposes controllers when leaving the page', (tester) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);

      final descriptionController = fieldController(tester, descriptionField);

      await tapBack(tester);

      expectSettingsPageClosed();

      expect(() => nameController.addListener(() {}), throwsFlutterError);

      expect(
        () => descriptionController.addListener(() {}),
        throwsFlutterError,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('disposes controllers after session invalidation', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);

      final descriptionController = fieldController(tester, descriptionField);

      await invalidatePageSession(tester);

      expectAdministrativeDataCleared();

      expect(() => nameController.addListener(() {}), throwsFlutterError);

      expect(
        () => descriptionController.addListener(() {}),
        throwsFlutterError,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('disposes controllers after privilege revocation', (
      tester,
    ) async {
      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);

      final descriptionController = fieldController(tester, descriptionField);

      await demotePageAdministrator(tester);

      expectAdministrativeDataCleared();

      expect(() => nameController.addListener(() {}), throwsFlutterError);

      expect(
        () => descriptionController.addListener(() {}),
        throwsFlutterError,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('disposes controllers after an unauthorized save response', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unauthorized);
      };

      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);

      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expectAdministrativeDataCleared();

      expect(() => nameController.addListener(() {}), throwsFlutterError);

      expect(
        () => descriptionController.addListener(() {}),
        throwsFlutterError,
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('disposes controllers after a forbidden save response', (
      tester,
    ) async {
      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.forbidden);
      };

      await pumpPage(tester);

      final nameController = fieldController(tester, nameField);

      final descriptionController = fieldController(tester, descriptionField);

      await editName(tester, 'Travel Club');
      await tapSave(tester);

      expectAdministrativeDataCleared();

      expect(() => nameController.addListener(() {}), throwsFlutterError);

      expect(
        () => descriptionController.addListener(() {}),
        throwsFlutterError,
      );

      expect(tester.takeException(), isNull);
    });
  });
  group('InstanceSettingsPage - Dialog ownership', () {
    testWidgets(
      'clearing settings disposes the editor and dismisses registration confirmation',
      (tester) async {
        await pumpPage(tester);

        final nameController = fieldController(tester, nameField);
        final descriptionController = fieldController(tester, descriptionField);

        await toggleRegistration(tester);
        await tapSave(tester);

        expect(registrationDialog, findsOneWidget);
        expect(repository.updateCalls, 0);

        cubit.clear();

        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        // Process the Cubit notification.
        await flushDialogRemoval(tester);

        expectNoEditableSettings();

        expect(
          () => nameController.addListener(() {}),
          throwsFlutterError,
          reason: 'The removed editor must dispose its name controller.',
        );

        expect(
          () => descriptionController.addListener(() {}),
          throwsFlutterError,
          reason: 'The removed editor must dispose its description controller.',
        );

        expect(
          registrationDialog,
          findsNothing,
          reason: 'The confirmation must not outlive its owning editor.',
        );

        expect(registrationConfirmButton, findsNothing);
        expect(registrationCancelButton, findsNothing);

        expectSettingsPageVisible();

        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 0);

        expect(tester.takeException(), isNull);
      },
    );
  });
}
