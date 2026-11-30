import 'dart:async';

import 'package:beenaround/features/administration/application/instance_settings_cubit.dart';
import 'package:beenaround/features/administration/application/instance_settings_state.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings_repository.dart';
import 'package:beenaround/features/administration/domain/instance_settings_update_request.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fixtures/instance_settings_fixture.dart';

// const adminUser = AuthenticatedUser(
//   id: 'admin-1',
//   username: 'admin',
//   displayName: 'Administrator',
//   isAdmin: true,
// );
// const regularUser = AuthenticatedUser(
//   id: 'user-1',
//   username: 'regularuser',
//   displayName: 'Regular User',
//   isAdmin: false,
// );

// const secondAdmin = AuthenticatedUser(
//   id: 'admin-2',
//   username: 'anotheradmin',
//   displayName: 'Another Administrator',
//   isAdmin: true,
// );

// const demotedAdmin = AuthenticatedUser(
//   id: 'admin-1',
//   username: 'admin',
//   displayName: 'Administrator',
//   isAdmin: false,
// );

class FakeInstanceSettingsRepository implements InstanceSettingsRepository {
  Future<InstanceSettings> Function()? onGet;

  Future<InstanceSettings> Function(InstanceSettingsUpdateRequest request)?
  onUpdate;

  int getCalls = 0;

  final updateRequests = <InstanceSettingsUpdateRequest>[];

  int get updateCalls => updateRequests.length;

  @override
  Future<InstanceSettings> getSettings() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('GET handler not configured.');
    }

    return handler();
  }

  @override
  Future<InstanceSettings> updateSettings(
    InstanceSettingsUpdateRequest request,
  ) {
    updateRequests.add(request);

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('PATCH handler not configured.');
    }

    return handler(request);
  }
}

class FakeSessionRepository implements SessionRepository {
  AuthenticatedUser currentUser = adminUser;

  int getCurrentUserCalls = 0;
  int logoutCalls = 0;

  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    getCurrentUserCalls++;

    return currentUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {
    logoutCalls++;
  }
}

InstanceSettings createSettings({
  String instanceName = 'BeenAround',
  String? instanceDescription = 'Our travel history.',
  bool allowPublicRegistration = false,
  DateTime? updatedAt,
}) {
  return InstanceSettings(
    instanceName: instanceName,
    instanceDescription: instanceDescription,
    allowPublicRegistration: allowPublicRegistration,
    createdAt: DateTime.utc(2026, 11, 28),
    updatedAt: updatedAt ?? DateTime.utc(2026, 11, 29),
  );
}

void main() {
  late FakeInstanceSettingsRepository repository;
  late FakeSessionRepository sessionRepository;
  late AuthCubit authCubit;
  late InstanceSettingsCubit cubit;
  late InstanceSettings original;

  setUp(() async {
    original = createSettings();
    repository = FakeInstanceSettingsRepository();
    sessionRepository = FakeSessionRepository();

    repository.onGet = () async => original;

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

  Future<void> loadSettings() async {
    await cubit.loadSettings();

    expect(cubit.state.phase, InstanceSettingsPhase.ready);
    expect(cubit.state.settings, same(original));
    expect(cubit.state.hasChanges, isFalse);
  }

  Future<void> flushAuthEvents() async {
    await Future<void>.delayed(Duration.zero);
  }

  void expectClearedSettings() {
    expect(cubit.state.phase, InstanceSettingsPhase.initial);
    expect(cubit.state.settings, isNull);
    expect(cubit.state.draft, isNull);
    expect(cubit.state.administrationFailure, isNull);
    expect(cubit.state.settingsFailure, isNull);
    expect(cubit.state.hasSettings, isFalse);
    expect(cubit.state.hasChanges, isFalse);
    expect(cubit.state.canEdit, isFalse);
    expect(cubit.state.canSave, isFalse);
  }

  Future<void> demoteAdministrator() async {
    final generation = authCubit.sessionGeneration;

    sessionRepository.currentUser = demotedAdmin;

    expect(
      await authCubit.revalidateAuthenticatedIdentity(
        expectedSessionGeneration: generation,
      ),
      isTrue,
    );

    expect(authCubit.sessionGeneration, generation);
    expect(authCubit.state.user?.id, adminUser.id);
    expect(authCubit.state.user?.isAdmin, isFalse);

    await flushAuthEvents();
  }

  Future<void> invalidateAuthentication() async {
    await authCubit.invalidateSession(
      expectedGeneration: authCubit.sessionGeneration,
    );

    await flushAuthEvents();
  }

  group('InstanceSettingsCubit - Loading', () {
    test('starts without administrative data', () {
      expect(cubit.state.phase, InstanceSettingsPhase.initial);
      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);
      expect(repository.getCalls, 0);
      expect(repository.updateCalls, 0);
    });

    test('loads confirmed settings and initializes the draft', () async {
      await loadSettings();

      expect(repository.getCalls, 1);
      expect(cubit.state.draft?.instanceName, 'BeenAround');
      expect(cubit.state.draft?.instanceDescription, 'Our travel history.');
      expect(cubit.state.draft?.allowPublicRegistration, isFalse);
      expect(cubit.state.canEdit, isTrue);
      expect(cubit.state.canSave, isFalse);
    });

    test('loads settings with an absent description', () async {
      original = createSettings(instanceDescription: null);

      await loadSettings();

      expect(cubit.state.settings?.instanceDescription, isNull);
      expect(cubit.state.draft?.instanceDescription, isEmpty);
    });

    test('exposes loading state while the request is pending', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.settings, isNull);
      expect(cubit.state.draft, isNull);
      expect(cubit.state.canEdit, isFalse);

      pending.complete(original);

      await loading;

      expect(cubit.state.isReady, isTrue);
    });

    test('does not reload an already initialized form', () async {
      await loadSettings();
      await cubit.loadSettings();

      expect(repository.getCalls, 1);
    });

    test('additional load does not discard unsaved changes', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      await cubit.loadSettings();

      expect(repository.getCalls, 1);
      expect(cubit.state.draft?.instanceName, 'Travel Together');
      expect(cubit.state.hasChanges, isTrue);
    });

    for (final failure in [
      AdministrationFailure.unavailable,
      AdministrationFailure.unexpected,
    ]) {
      test('load failure $failure allows retry', () async {
        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await cubit.loadSettings();

        expect(cubit.state.hasLoadFailure, isTrue);
        expect(cubit.state.administrationFailure, failure);
        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);

        repository.onGet = () async => original;

        await loadSettings();

        expect(repository.getCalls, 2);
        expect(cubit.state.administrationFailure, isNull);
      });
    }

    test('unexpected loading exception maps to unexpected', () async {
      repository.onGet = () async {
        throw StateError('Unexpected loading error.');
      };

      await cubit.loadSettings();

      expect(cubit.state.hasLoadFailure, isTrue);
      expect(
        cubit.state.administrationFailure,
        AdministrationFailure.unexpected,
      );
    });
  });

  group('InstanceSettingsCubit - Editing', () {
    test('edits the name without changing the confirmed snapshot', () async {
      await loadSettings();

      cubit.updateName(' Travel Together ');

      expect(cubit.state.settings, same(original));
      expect(cubit.state.draft?.instanceName, ' Travel Together ');
      expect(cubit.state.draft?.normalizedName, 'Travel Together');
      expect(cubit.state.hasChanges, isTrue);
      expect(cubit.state.canSave, isTrue);
      expect(repository.updateCalls, 0);
    });

    test('edits the description locally', () async {
      await loadSettings();

      cubit.updateDescription(' First\r\nSecond ');

      expect(cubit.state.draft?.instanceDescription, ' First\r\nSecond ');
      expect(cubit.state.draft?.normalizedDescription, 'First\nSecond');
      expect(cubit.state.hasChanges, isTrue);
      expect(repository.updateCalls, 0);
    });

    test('edits the registration policy locally', () async {
      await loadSettings();

      cubit.updatePublicRegistration(true);

      expect(cubit.state.draft?.allowPublicRegistration, isTrue);
      expect(cubit.state.settings?.allowPublicRegistration, isFalse);
      expect(cubit.state.requiresRegistrationConfirmation, isTrue);
      expect(repository.updateCalls, 0);
    });

    test('invalid name disables saving', () async {
      await loadSettings();

      cubit.updateName('');

      expect(cubit.state.draft?.nameError, isNotNull);
      expect(cubit.state.isValid, isFalse);
      expect(cubit.state.canSave, isFalse);
      expect(cubit.state.canDiscard, isTrue);
    });

    test('invalid description disables saving', () async {
      await loadSettings();

      cubit.updateDescription('a' * 501);

      expect(cubit.state.draft?.descriptionError, isNotNull);
      expect(cubit.state.canSave, isFalse);
    });

    test('correcting an invalid field restores saving', () async {
      await loadSettings();

      cubit.updateName('');

      expect(cubit.state.canSave, isFalse);

      cubit.updateName('Travel Together');

      expect(cubit.state.draft?.nameError, isNull);
      expect(cubit.state.canSave, isTrue);
    });

    test('normalization-only changes do not enable saving', () async {
      await loadSettings();

      cubit.updateName(' BeenAround ');
      cubit.updateDescription(' Our travel history. ');

      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.canSave, isFalse);
    });

    test('restoring the original name removes changes', () async {
      await loadSettings();

      cubit.updateName('Travel Together');
      cubit.updateName('BeenAround');

      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.canSave, isFalse);
    });

    test('identical edits do not emit a new state', () async {
      await loadSettings();

      final previous = cubit.state;

      cubit.updateName('BeenAround');
      cubit.updateDescription('Our travel history.');
      cubit.updatePublicRegistration(false);

      expect(cubit.state, same(previous));
    });

    test('editing is ignored before settings are loaded', () {
      cubit.updateName('Travel Together');
      cubit.updateDescription('New description.');
      cubit.updatePublicRegistration(true);

      expect(cubit.state.phase, InstanceSettingsPhase.initial);
      expect(cubit.state.draft, isNull);
    });

    test('discard restores all confirmed fields', () async {
      await loadSettings();

      cubit.updateName('Travel Together');
      cubit.updateDescription('');
      cubit.updatePublicRegistration(true);

      cubit.discardChanges();

      expect(cubit.state.settings, same(original));
      expect(cubit.state.draft?.instanceName, 'BeenAround');
      expect(cubit.state.draft?.instanceDescription, 'Our travel history.');
      expect(cubit.state.draft?.allowPublicRegistration, isFalse);
      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.canSave, isFalse);
      expect(repository.updateCalls, 0);
    });

    test('discard restores invalid edited fields', () async {
      await loadSettings();

      cubit.updateName('');
      cubit.updateDescription('a' * 501);

      cubit.discardChanges();

      expect(cubit.state.isValid, isTrue);
      expect(cubit.state.hasChanges, isFalse);
    });

    test('discard before loading is ignored', () {
      cubit.discardChanges();

      expect(cubit.state.phase, InstanceSettingsPhase.initial);
    });
  });

  group('InstanceSettingsCubit - Saving', () {
    test('does not save before loading settings', () async {
      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
    });

    test('does not save unchanged settings', () async {
      await loadSettings();

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
    });

    test('does not save normalization-only changes', () async {
      await loadSettings();

      cubit.updateName(' BeenAround ');

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
    });

    test('does not save invalid settings', () async {
      await loadSettings();

      cubit.updateName('');

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
    });

    test('saves only the normalized changed name', () async {
      await loadSettings();

      final updated = createSettings(instanceName: 'Travel Together');

      repository.onUpdate = (_) async => updated;

      cubit.updateName(' Travel Together ');

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateCalls, 1);
      expect(repository.updateRequests.single.toJson(), {
        'instance_name': 'Travel Together',
      });

      expect(cubit.state.settings, same(updated));
      expect(cubit.state.draft?.instanceName, 'Travel Together');
      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.isReady, isTrue);
    });

    test('saves a normalized multiline description', () async {
      await loadSettings();

      repository.onUpdate = (_) async =>
          createSettings(instanceDescription: 'First\nSecond');

      cubit.updateDescription(' First\r\nSecond ');

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateRequests.single.toJson(), {
        'instance_description': 'First\nSecond',
      });
    });

    test('saves explicit description removal', () async {
      await loadSettings();

      repository.onUpdate = (_) async =>
          createSettings(instanceDescription: null);

      cubit.updateDescription(' \t ');

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateRequests.single.toJson(), {
        'instance_description': null,
      });

      expect(cubit.state.settings?.instanceDescription, isNull);
      expect(cubit.state.draft?.instanceDescription, isEmpty);
      expect(cubit.state.hasChanges, isFalse);
    });

    test('registration cannot be enabled without confirmation', () async {
      await loadSettings();

      cubit.updatePublicRegistration(true);

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
      expect(cubit.state.requiresRegistrationConfirmation, isTrue);
      expect(cubit.state.hasChanges, isTrue);
    });

    test('confirmed registration enablement is submitted', () async {
      await loadSettings();

      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: true);

      cubit.updatePublicRegistration(true);

      expect(await cubit.saveChanges(confirmPublicRegistration: true), isTrue);

      expect(repository.updateRequests.single.toJson(), {
        'allow_public_registration': true,
      });

      expect(cubit.state.requiresRegistrationConfirmation, isFalse);
      expect(cubit.state.hasChanges, isFalse);
    });

    test('disabling registration does not require confirmation', () async {
      original = createSettings(allowPublicRegistration: true);

      await loadSettings();

      repository.onUpdate = (_) async =>
          createSettings(allowPublicRegistration: false);

      cubit.updatePublicRegistration(false);

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateRequests.single.toJson(), {
        'allow_public_registration': false,
      });
    });

    test('saves all changed fields in one request', () async {
      await loadSettings();

      repository.onUpdate = (_) async => createSettings(
        instanceName: 'Travel Together',
        instanceDescription: null,
        allowPublicRegistration: true,
      );

      cubit.updateName(' Travel Together ');
      cubit.updateDescription('');
      cubit.updatePublicRegistration(true);

      expect(await cubit.saveChanges(confirmPublicRegistration: true), isTrue);

      expect(repository.updateCalls, 1);
      expect(repository.updateRequests.single.toJson(), {
        'instance_name': 'Travel Together',
        'instance_description': null,
        'allow_public_registration': true,
      });
    });

    test('uses the complete server-confirmed response', () async {
      await loadSettings();

      final updated = createSettings(
        instanceName: 'Server Confirmed Name',
        instanceDescription: 'Server description.',
        allowPublicRegistration: true,
        updatedAt: DateTime.utc(2026, 11, 30),
      );

      repository.onUpdate = (_) async => updated;

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isTrue);

      expect(cubit.state.settings, same(updated));
      expect(cubit.state.draft?.instanceName, 'Server Confirmed Name');
      expect(cubit.state.draft?.instanceDescription, 'Server description.');
      expect(cubit.state.draft?.allowPublicRegistration, isTrue);
      expect(cubit.state.hasChanges, isFalse);
    });

    test('subsequent saves compare against the latest snapshot', () async {
      await loadSettings();

      repository.onUpdate = (_) async =>
          createSettings(instanceName: 'Travel Together');

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isTrue);

      repository.onUpdate = (_) async => createSettings(
        instanceName: 'Travel Together',
        instanceDescription: 'New description.',
      );

      cubit.updateDescription('New description.');

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateCalls, 2);
      expect(repository.updateRequests.last.toJson(), {
        'instance_description': 'New description.',
      });
    });

    test('saving retains the original snapshot and draft', () async {
      await loadSettings();

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      cubit.updateName('Travel Together');

      final draft = cubit.state.draft;
      final saving = cubit.saveChanges();

      expect(cubit.state.isSaving, isTrue);
      expect(cubit.state.settings, same(original));
      expect(cubit.state.draft, same(draft));
      expect(cubit.state.canEdit, isFalse);
      expect(cubit.state.canSave, isFalse);

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isTrue);
      expect(cubit.state.isReady, isTrue);
    });
  });

  group('InstanceSettingsCubit - Save failures', () {
    for (final failure in [
      AdministrationFailure.unavailable,
      AdministrationFailure.unexpected,
    ]) {
      test('save failure $failure preserves local edits', () async {
        await loadSettings();

        repository.onUpdate = (_) async {
          throw AdministrationException(failure);
        };

        cubit.updateName('Travel Together');

        final draft = cubit.state.draft;

        expect(await cubit.saveChanges(), isFalse);

        expect(cubit.state.hasSaveFailure, isTrue);
        expect(cubit.state.administrationFailure, failure);
        expect(cubit.state.settings, same(original));
        expect(cubit.state.draft, same(draft));
        expect(cubit.state.hasChanges, isTrue);
        expect(cubit.state.canSave, isTrue);
      });
    }

    test('backend validation failure preserves the draft', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw const InstanceSettingsException(
          InstanceSettingsFailure.validation,
        );
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      expect(cubit.state.hasSaveFailure, isTrue);
      expect(cubit.state.settingsFailure, InstanceSettingsFailure.validation);
      expect(cubit.state.administrationFailure, isNull);
      expect(cubit.state.draft?.instanceName, 'Travel Together');
      expect(cubit.state.canSave, isTrue);
    });

    test('unexpected save exception preserves local edits', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw StateError('Unexpected save error.');
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      expect(cubit.state.hasSaveFailure, isTrue);
      expect(
        cubit.state.administrationFailure,
        AdministrationFailure.unexpected,
      );
      expect(cubit.state.draft?.instanceName, 'Travel Together');
    });

    test('failed save can be retried successfully', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      repository.onUpdate = (_) async =>
          createSettings(instanceName: 'Travel Together');

      expect(await cubit.saveChanges(), isTrue);

      expect(repository.updateCalls, 2);
      expect(cubit.state.hasChanges, isFalse);
      expect(cubit.state.administrationFailure, isNull);
      expect(cubit.state.settingsFailure, isNull);
    });

    test('editing clears a recoverable save failure', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      cubit.updateName('Exploring the World');

      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.administrationFailure, isNull);
      expect(cubit.state.draft?.instanceName, 'Exploring the World');
      expect(cubit.state.hasChanges, isTrue);
    });

    test('editing clears a backend validation failure', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw const InstanceSettingsException(
          InstanceSettingsFailure.validation,
        );
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      cubit.updateDescription('New description.');

      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.settingsFailure, isNull);
      expect(cubit.state.hasChanges, isTrue);
    });

    test('discard clears recoverable save errors and local edits', () async {
      await loadSettings();

      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      cubit.updateName('Travel Together');

      expect(await cubit.saveChanges(), isFalse);

      cubit.discardChanges();

      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.settings, same(original));
      expect(cubit.state.draft?.instanceName, 'BeenAround');
      expect(cubit.state.administrationFailure, isNull);
      expect(cubit.state.hasChanges, isFalse);
    });
  });
  group('InstanceSettingsCubit - Authorization', () {
    test('unauthenticated user cannot load settings', () async {
      await invalidateAuthentication();

      await cubit.loadSettings();

      expect(repository.getCalls, 0);
      expectClearedSettings();
    });

    test('regular user cannot load settings', () async {
      await cubit.close();

      await authCubit.acceptLogin(const LoginResult(user: regularUser));

      cubit = InstanceSettingsCubit(
        repository: repository,
        authCubit: authCubit,
      );

      await cubit.loadSettings();

      expect(repository.getCalls, 0);
      expectClearedSettings();
    });

    test('unauthenticated user cannot edit or save settings', () async {
      await loadSettings();
      await invalidateAuthentication();

      cubit.updateName('Unauthorized name');
      cubit.updateDescription('Unauthorized description');
      cubit.updatePublicRegistration(true);
      cubit.discardChanges();

      expect(await cubit.saveChanges(confirmPublicRegistration: true), isFalse);

      expect(repository.updateCalls, 0);
      expectClearedSettings();
    });

    for (final failure in [
      AdministrationFailure.unauthorized,
      AdministrationFailure.forbidden,
    ]) {
      final expectedPhase = failure == AdministrationFailure.unauthorized
          ? InstanceSettingsPhase.unauthorized
          : InstanceSettingsPhase.forbidden;

      test('GET $failure discards administrative data', () async {
        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await cubit.loadSettings();

        expect(cubit.state.phase, expectedPhase);
        expect(cubit.state.administrationFailure, failure);
        expect(cubit.state.isAccessDenied, isTrue);
        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);
        expect(cubit.state.canEdit, isFalse);
        expect(cubit.state.canSave, isFalse);
      });

      test('GET $failure prevents further requests', () async {
        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await cubit.loadSettings();

        repository.onGet = () async => original;

        await cubit.loadSettings();

        expect(repository.getCalls, 1);
        expect(cubit.state.phase, expectedPhase);
      });

      test('PATCH $failure discards confirmed settings and edits', () async {
        await loadSettings();

        cubit.updateName('Unsaved name');
        cubit.updateDescription('Unsaved description');
        cubit.updatePublicRegistration(true);

        repository.onUpdate = (_) async {
          throw AdministrationException(failure);
        };

        expect(
          await cubit.saveChanges(confirmPublicRegistration: true),
          isFalse,
        );

        expect(cubit.state.phase, expectedPhase);
        expect(cubit.state.administrationFailure, failure);
        expect(cubit.state.isAccessDenied, isTrue);
        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);
        expect(cubit.state.hasChanges, isFalse);
        expect(cubit.state.canEdit, isFalse);
        expect(cubit.state.canSave, isFalse);
      });

      test('PATCH $failure prevents editing and further requests', () async {
        await loadSettings();

        cubit.updateName('Travel Together');

        repository.onUpdate = (_) async {
          throw AdministrationException(failure);
        };

        expect(await cubit.saveChanges(), isFalse);

        cubit.updateName('Another name');
        cubit.updateDescription('Another description');
        cubit.updatePublicRegistration(true);
        cubit.discardChanges();

        await cubit.loadSettings();

        expect(
          await cubit.saveChanges(confirmPublicRegistration: true),
          isFalse,
        );

        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 1);
        expect(cubit.state.phase, expectedPhase);
        expect(cubit.state.settings, isNull);
        expect(cubit.state.draft, isNull);
      });
      test('clear cannot restore access after $failure', () async {
        repository.onGet = () async {
          throw AdministrationException(failure);
        };

        await cubit.loadSettings();

        expect(cubit.state.isAccessDenied, isTrue);

        cubit.clear();

        repository.onGet = () async => original;

        await cubit.loadSettings();

        expect(repository.getCalls, 1);
        expectClearedSettings();
      });

      test('PATCH $failure remains terminal after clear', () async {
        await loadSettings();

        cubit.updateName('Travel Together');

        repository.onUpdate = (_) async {
          throw AdministrationException(failure);
        };

        expect(await cubit.saveChanges(), isFalse);

        cubit.clear();

        await cubit.loadSettings();

        expect(repository.getCalls, 1);
        expect(repository.updateCalls, 1);
        expectClearedSettings();
      });
    }
  });
  group('InstanceSettingsCubit - Authentication lifecycle', () {
    test('session invalidation clears loaded settings', () async {
      await loadSettings();

      await invalidateAuthentication();

      expectClearedSettings();
    });

    test('session invalidation clears unsaved edits', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');
      cubit.updateDescription('Unsaved description');
      cubit.updatePublicRegistration(true);

      await invalidateAuthentication();

      expectClearedSettings();
    });

    test('session invalidation clears recoverable save failures', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      repository.onUpdate = (_) async {
        throw const AdministrationException(AdministrationFailure.unavailable);
      };

      expect(await cubit.saveChanges(), isFalse);
      expect(cubit.state.hasSaveFailure, isTrue);

      await invalidateAuthentication();

      expectClearedSettings();
    });

    test('administrator demotion clears loaded settings', () async {
      await loadSettings();

      await demoteAdministrator();

      expectClearedSettings();
    });

    test('administrator demotion clears unsaved changes', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');
      cubit.updateDescription('Unsaved description');
      cubit.updatePublicRegistration(true);

      await demoteAdministrator();

      expectClearedSettings();
    });

    test('demoted administrator cannot request settings', () async {
      await loadSettings();

      await demoteAdministrator();
      await cubit.loadSettings();

      expect(repository.getCalls, 1);
      expectClearedSettings();
    });

    test('demoted administrator cannot submit changes', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      await demoteAdministrator();

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
      expectClearedSettings();
    });

    test(
      'restored privileges do not reactivate an invalidated Cubit',
      () async {
        await loadSettings();

        final generation = authCubit.sessionGeneration;

        await demoteAdministrator();

        sessionRepository.currentUser = adminUser;

        expect(
          await authCubit.revalidateAuthenticatedIdentity(
            expectedSessionGeneration: generation,
          ),
          isTrue,
        );

        await flushAuthEvents();

        expect(authCubit.state.user?.isAdmin, isTrue);
        expect(authCubit.sessionGeneration, generation);

        await cubit.loadSettings();

        expect(repository.getCalls, 1);
        expectClearedSettings();
      },
    );

    test('login as another administrator clears settings and edits', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');

      await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

      await flushAuthEvents();

      expectClearedSettings();
    });

    test('another administrator cannot reuse the original Cubit', () async {
      await loadSettings();

      await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

      await flushAuthEvents();

      await cubit.loadSettings();

      expect(repository.getCalls, 1);
      expectClearedSettings();
    });

    test('new session for the same administrator clears settings', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');

      final previousGeneration = authCubit.sessionGeneration;

      await authCubit.acceptLogin(const LoginResult(user: adminUser));

      await flushAuthEvents();

      expect(authCubit.sessionGeneration, isNot(previousGeneration));

      expectClearedSettings();

      await cubit.loadSettings();

      expect(repository.getCalls, 1);
    });

    test(
      'identity update within the same session preserves settings',
      () async {
        await loadSettings();

        cubit.updateName('Unsaved name');

        final previousState = cubit.state;
        final generation = authCubit.sessionGeneration;

        expect(
          authCubit.updateAuthenticatedIdentity(
            expectedSessionGeneration: generation,
            userId: adminUser.id,
            username: 'updatedadmin',
            displayName: 'Updated Administrator',
          ),
          isTrue,
        );

        await flushAuthEvents();

        expect(authCubit.sessionGeneration, generation);
        expect(cubit.state, same(previousState));
        expect(cubit.state.settings, same(original));
        expect(cubit.state.draft?.instanceName, 'Unsaved name');
        expect(cubit.state.hasChanges, isTrue);
      },
    );

    test('unchanged backend identity preserves the draft', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');

      final previousState = cubit.state;

      expect(
        await authCubit.revalidateAuthenticatedIdentity(
          expectedSessionGeneration: authCubit.sessionGeneration,
        ),
        isTrue,
      );

      await flushAuthEvents();

      expect(sessionRepository.getCurrentUserCalls, 1);
      expect(cubit.state, same(previousState));
    });

    test(
      'new Cubit can load settings for a new administrator session',
      () async {
        await loadSettings();

        await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

        await flushAuthEvents();

        expectClearedSettings();

        await cubit.close();

        cubit = InstanceSettingsCubit(
          repository: repository,
          authCubit: authCubit,
        );

        await loadSettings();

        expect(repository.getCalls, 2);
        expect(cubit.state.canEdit, isTrue);
      },
    );
  });
  group('InstanceSettingsCubit - Stale responses', () {
    final sessionChanges = <String, Future<void> Function()>{
      'session invalidation': () => invalidateAuthentication(),
      'administrator demotion': () => demoteAdministrator(),
      'different administrator': () async {
        await authCubit.acceptLogin(const LoginResult(user: secondAdmin));

        await flushAuthEvents();
      },
      'new session for same administrator': () async {
        await authCubit.acceptLogin(const LoginResult(user: adminUser));

        await flushAuthEvents();
      },
    };

    for (final entry in sessionChanges.entries) {
      test('ignores successful GET after ${entry.key}', () async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        final loading = cubit.loadSettings();

        expect(cubit.state.isLoading, isTrue);

        await entry.value();

        expectClearedSettings();

        pending.complete(original);

        await loading;

        expectClearedSettings();
      });

      test('ignores failed GET after ${entry.key}', () async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        final loading = cubit.loadSettings();

        await entry.value();

        pending.completeError(
          const AdministrationException(AdministrationFailure.unavailable),
        );

        await loading;

        expectClearedSettings();
      });

      test('ignores successful PATCH after ${entry.key}', () async {
        await loadSettings();

        cubit.updateName('Travel Together');

        final pending = Completer<InstanceSettings>();

        repository.onUpdate = (_) => pending.future;

        final saving = cubit.saveChanges();

        expect(cubit.state.isSaving, isTrue);

        await entry.value();

        expectClearedSettings();

        pending.complete(createSettings(instanceName: 'Travel Together'));

        expect(await saving, isFalse);
        expectClearedSettings();
      });

      test('ignores failed PATCH after ${entry.key}', () async {
        await loadSettings();

        cubit.updateName('Travel Together');

        final pending = Completer<InstanceSettings>();

        repository.onUpdate = (_) => pending.future;

        final saving = cubit.saveChanges();

        await entry.value();

        pending.completeError(
          const AdministrationException(AdministrationFailure.unavailable),
        );

        expect(await saving, isFalse);
        expectClearedSettings();
      });
    }

    test('ignores stale backend validation failure', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      await invalidateAuthentication();

      pending.completeError(
        const InstanceSettingsException(InstanceSettingsFailure.validation),
      );

      expect(await saving, isFalse);
      expectClearedSettings();
    });

    test('ignores stale unexpected GET exception', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      await invalidateAuthentication();

      pending.completeError(StateError('Stale GET exception.'));

      await loading;

      expectClearedSettings();
    });

    test('ignores stale unexpected PATCH exception', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      await invalidateAuthentication();

      pending.completeError(StateError('Stale PATCH exception.'));

      expect(await saving, isFalse);
      expectClearedSettings();
    });

    test(
      'same-session identity update does not invalidate pending GET',
      () async {
        final pending = Completer<InstanceSettings>();

        repository.onGet = () => pending.future;

        final loading = cubit.loadSettings();

        expect(
          authCubit.updateAuthenticatedIdentity(
            expectedSessionGeneration: authCubit.sessionGeneration,
            userId: adminUser.id,
            username: 'updatedadmin',
            displayName: 'Updated Administrator',
          ),
          isTrue,
        );

        await flushAuthEvents();

        pending.complete(original);

        await loading;

        expect(cubit.state.isReady, isTrue);
        expect(cubit.state.settings, same(original));
      },
    );

    test(
      'same-session identity update does not invalidate pending PATCH',
      () async {
        await loadSettings();

        cubit.updateName('Travel Together');

        final pending = Completer<InstanceSettings>();

        repository.onUpdate = (_) => pending.future;

        final saving = cubit.saveChanges();

        expect(
          authCubit.updateAuthenticatedIdentity(
            expectedSessionGeneration: authCubit.sessionGeneration,
            userId: adminUser.id,
            username: 'updatedadmin',
            displayName: 'Updated Administrator',
          ),
          isTrue,
        );

        await flushAuthEvents();

        final updated = createSettings(instanceName: 'Travel Together');

        pending.complete(updated);

        expect(await saving, isTrue);
        expect(cubit.state.settings, same(updated));
        expect(cubit.state.hasChanges, isFalse);
      },
    );
  });
  group('InstanceSettingsCubit - Concurrent operations', () {
    test('prevents duplicate GET requests', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final first = cubit.loadSettings();
      final second = cubit.loadSettings();

      expect(repository.getCalls, 1);

      pending.complete(original);

      await Future.wait([first, second]);

      expect(repository.getCalls, 1);
      expect(cubit.state.isReady, isTrue);
    });

    test('prevents duplicate PATCH requests', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final first = cubit.saveChanges();
      final second = cubit.saveChanges();

      expect(await second, isFalse);
      expect(repository.updateCalls, 1);

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await first, isTrue);
      expect(repository.updateCalls, 1);
    });

    test('cannot save while initial settings are loading', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);

      pending.complete(original);

      await loading;
    });

    test('cannot edit while initial settings are loading', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      cubit.updateName('Ignored name');
      cubit.updateDescription('Ignored description');
      cubit.updatePublicRegistration(true);

      expect(cubit.state.draft, isNull);
      expect(cubit.state.isLoading, isTrue);

      pending.complete(original);

      await loading;

      expect(cubit.state.draft?.instanceName, original.instanceName);
      expect(cubit.state.hasChanges, isFalse);
    });

    test('cannot discard while initial settings are loading', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      final previousState = cubit.state;

      cubit.discardChanges();

      expect(cubit.state, same(previousState));

      pending.complete(original);

      await loading;
    });

    test('cannot edit any field while saving', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();
      final previousState = cubit.state;

      cubit.updateName('Ignored name');
      cubit.updateDescription('Ignored description');
      cubit.updatePublicRegistration(true);

      expect(cubit.state, same(previousState));
      expect(cubit.state.draft?.instanceName, 'Travel Together');

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isTrue);
    });

    test('cannot discard changes while saving', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();
      final previousState = cubit.state;

      cubit.discardChanges();

      expect(cubit.state, same(previousState));

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isTrue);
    });

    test('cannot load settings while saving', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      await cubit.loadSettings();

      expect(repository.getCalls, 1);
      expect(cubit.state.isSaving, isTrue);

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isTrue);
    });

    test(
      'failed registration enablement requires confirmation again',
      () async {
        await loadSettings();

        cubit.updatePublicRegistration(true);

        repository.onUpdate = (_) async {
          throw const AdministrationException(
            AdministrationFailure.unavailable,
          );
        };

        expect(
          await cubit.saveChanges(confirmPublicRegistration: true),
          isFalse,
        );

        expect(cubit.state.requiresRegistrationConfirmation, isTrue);
        expect(repository.updateCalls, 1);

        repository.onUpdate = (_) async =>
            createSettings(allowPublicRegistration: true);

        expect(await cubit.saveChanges(), isFalse);
        expect(repository.updateCalls, 1);

        expect(
          await cubit.saveChanges(confirmPublicRegistration: true),
          isTrue,
        );

        expect(repository.updateCalls, 2);
        expect(cubit.state.hasChanges, isFalse);
      },
    );
  });
  group('InstanceSettingsCubit - Explicit invalidation', () {
    test('clear removes confirmed settings and local edits', () async {
      await loadSettings();

      cubit.updateName('Unsaved name');
      cubit.updatePublicRegistration(true);

      cubit.clear();

      expectClearedSettings();
    });

    test('clear allows reloading within the same valid session', () async {
      await loadSettings();

      cubit.clear();

      await loadSettings();

      expect(repository.getCalls, 2);
    });

    test('clear invalidates a pending GET response', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      cubit.clear();

      pending.complete(original);

      await loading;

      expectClearedSettings();
    });

    test('clear invalidates a pending PATCH response', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      cubit.clear();

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isFalse);
      expectClearedSettings();
    });

    test('old GET cannot overwrite or unlock a newer GET', () async {
      final oldPending = Completer<InstanceSettings>();
      final newPending = Completer<InstanceSettings>();

      repository.onGet = () => oldPending.future;

      final oldLoading = cubit.loadSettings();

      cubit.clear();

      repository.onGet = () => newPending.future;

      final newLoading = cubit.loadSettings();

      oldPending.complete(createSettings(instanceName: 'Old instance'));

      await oldLoading;

      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.settings, isNull);

      await cubit.loadSettings();

      expect(repository.getCalls, 2);

      final latest = createSettings(instanceName: 'Latest instance');

      newPending.complete(latest);

      await newLoading;

      expect(cubit.state.settings, same(latest));
    });

    test('old PATCH cannot overwrite or unlock a newer GET', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final oldPending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => oldPending.future;

      final oldSaving = cubit.saveChanges();

      cubit.clear();

      final newPending = Completer<InstanceSettings>();

      repository.onGet = () => newPending.future;

      final newLoading = cubit.loadSettings();

      oldPending.complete(createSettings(instanceName: 'Old update'));

      expect(await oldSaving, isFalse);

      expect(cubit.state.isLoading, isTrue);
      expect(cubit.state.settings, isNull);

      await cubit.loadSettings();

      expect(repository.getCalls, 2);

      final latest = createSettings(instanceName: 'Latest instance');

      newPending.complete(latest);

      await newLoading;

      expect(cubit.state.settings, same(latest));
    });

    test('old PATCH cannot overwrite or unlock a newer PATCH', () async {
      await loadSettings();

      cubit.updateName('First update');

      final oldPending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => oldPending.future;

      final oldSaving = cubit.saveChanges();

      cubit.clear();

      await loadSettings();

      cubit.updateName('Second update');

      final newPending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => newPending.future;

      final newSaving = cubit.saveChanges();

      oldPending.complete(createSettings(instanceName: 'First update'));

      expect(await oldSaving, isFalse);

      expect(cubit.state.isSaving, isTrue);
      expect(cubit.state.draft?.instanceName, 'Second update');

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 2);

      final latest = createSettings(instanceName: 'Second update');

      newPending.complete(latest);

      expect(await newSaving, isTrue);
      expect(cubit.state.settings, same(latest));
    });

    test('failed old operation cannot overwrite a newer snapshot', () async {
      final oldPending = Completer<InstanceSettings>();

      repository.onGet = () => oldPending.future;

      final oldLoading = cubit.loadSettings();

      cubit.clear();

      final latest = createSettings(instanceName: 'Latest instance');

      repository.onGet = () async => latest;

      await cubit.loadSettings();

      oldPending.completeError(
        const AdministrationException(AdministrationFailure.forbidden),
      );

      await oldLoading;

      expect(cubit.state.isReady, isTrue);
      expect(cubit.state.settings, same(latest));
      expect(cubit.state.isAccessDenied, isFalse);
    });
  });
  group('InstanceSettingsCubit - Disposal', () {
    test('closing during GET ignores a successful response', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      await cubit.close();

      final previousState = cubit.state;

      pending.complete(original);

      await loading;

      expect(cubit.isClosed, isTrue);
      expect(cubit.state, same(previousState));
    });

    test('closing during GET ignores a failed response', () async {
      final pending = Completer<InstanceSettings>();

      repository.onGet = () => pending.future;

      final loading = cubit.loadSettings();

      await cubit.close();

      final previousState = cubit.state;

      pending.completeError(
        const AdministrationException(AdministrationFailure.unavailable),
      );

      await loading;

      expect(cubit.state, same(previousState));
    });

    test('closing during PATCH ignores a successful response', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      await cubit.close();

      final previousState = cubit.state;

      pending.complete(createSettings(instanceName: 'Travel Together'));

      expect(await saving, isFalse);
      expect(cubit.state, same(previousState));
    });

    test('closing during PATCH ignores a failed response', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      final pending = Completer<InstanceSettings>();

      repository.onUpdate = (_) => pending.future;

      final saving = cubit.saveChanges();

      await cubit.close();

      final previousState = cubit.state;

      pending.completeError(
        const AdministrationException(AdministrationFailure.unavailable),
      );

      expect(await saving, isFalse);
      expect(cubit.state, same(previousState));
    });

    test('closed Cubit ignores all public operations', () async {
      await loadSettings();

      await cubit.close();

      final previousState = cubit.state;

      await cubit.loadSettings();

      cubit.updateName('Ignored name');
      cubit.updateDescription('Ignored description');
      cubit.updatePublicRegistration(true);
      cubit.discardChanges();
      cubit.clear();

      expect(await cubit.saveChanges(confirmPublicRegistration: true), isFalse);

      expect(repository.getCalls, 1);
      expect(repository.updateCalls, 0);
      expect(cubit.state, same(previousState));
    });

    test('closed Cubit no longer reacts to authentication events', () async {
      await loadSettings();

      await cubit.close();

      final previousState = cubit.state;

      await invalidateAuthentication();

      expect(cubit.state, same(previousState));
    });

    test('closed AuthCubit prevents administrative operations', () async {
      await loadSettings();

      cubit.updateName('Travel Together');

      await authCubit.close();

      expect(await cubit.saveChanges(), isFalse);
      expect(repository.updateCalls, 0);
      expectClearedSettings();
    });
  });
}
