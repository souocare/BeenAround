import 'dart:async';
import 'dart:typed_data';

import 'package:beenaround/features/account/application/personal_export_cubit.dart';
import 'package:beenaround/features/account/application/personal_export_state.dart';
import 'package:beenaround/features/account/domain/personal_export_delivery.dart';
import 'package:beenaround/features/account/domain/personal_export_file.dart';
import 'package:beenaround/features/account/domain/personal_export_repository.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'change_password_cubit_test.dart' show FakeSessionRepository, testUser;

class FakePersonalExportRepository implements PersonalExportRepository {
  int calls = 0;

  late Future<PersonalExportFile> Function() onExport;

  @override
  Future<PersonalExportFile> exportPersonalData() {
    calls++;
    return onExport();
  }
}

class FakePersonalExportDelivery implements PersonalExportDelivery {
  int calls = 0;

  PersonalExportFile? receivedFile;

  Future<PersonalExportDeliveryResult> Function(
    bool Function() isSessionCurrent,
  )?
  onDeliver;

  @override
  Future<PersonalExportDeliveryResult> deliver(
    PersonalExportFile file, {
    required bool Function() isSessionCurrent,
  }) async {
    calls++;
    receivedFile = file;

    final handler = onDeliver;

    if (handler != null) {
      return handler(isSessionCurrent);
    }

    return PersonalExportDeliveryResult.completed;
  }
}

PersonalExportFile createExportFile() {
  return PersonalExportFile(
    bytes: Uint8List.fromList([123, 125]),
    filename: 'beenaround-export-2026-11-30.json',
  );
}

void main() {
  late AuthCubit authCubit;
  late FakePersonalExportRepository repository;
  late FakePersonalExportDelivery delivery;
  late PersonalExportCubit cubit;

  setUp(() async {
    repository = FakePersonalExportRepository();
    delivery = FakePersonalExportDelivery();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = PersonalExportCubit(
      repository: repository,
      delivery: delivery,
      authCubit: authCubit,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('downloads and delivers the original export file', () async {
    final file = createExportFile();

    repository.onExport = () async => file;

    await cubit.exportPersonalData();

    expect(repository.calls, 1);
    expect(delivery.calls, 1);
    expect(delivery.receivedFile, same(file));
    expect(cubit.state.phase, PersonalExportPhase.completed);
    expect(cubit.state.canExport, isTrue);
  });

  test('prevents concurrent exports', () async {
    final pending = Completer<PersonalExportFile>();

    repository.onExport = () => pending.future;

    final firstOperation = cubit.exportPersonalData();

    expect(cubit.state.phase, PersonalExportPhase.downloading);

    await cubit.exportPersonalData();

    expect(repository.calls, 1);

    pending.complete(createExportFile());

    await firstOperation;

    expect(delivery.calls, 1);
    expect(cubit.state.isCompleted, isTrue);
  });

  test('allows retry after an export failure', () async {
    repository.onExport = () async {
      throw const PersonalExportException(PersonalExportFailure.unavailable);
    };

    await cubit.exportPersonalData();

    expect(cubit.state.hasFailure, isTrue);
    expect(cubit.state.failure, PersonalExportFailure.unavailable);
    expect(delivery.calls, 0);

    repository.onExport = () async => createExportFile();

    await cubit.exportPersonalData();

    expect(repository.calls, 2);
    expect(delivery.calls, 1);
    expect(cubit.state.isCompleted, isTrue);
  });

  test('dismissed delivery returns to idle', () async {
    repository.onExport = () async => createExportFile();

    delivery.onDeliver = (_) async {
      return PersonalExportDeliveryResult.dismissed;
    };

    await cubit.exportPersonalData();

    expect(cubit.state.phase, PersonalExportPhase.idle);
    expect(cubit.state.failure, isNull);
  });

  test('discards a downloaded file after session invalidation', () async {
    final pending = Completer<PersonalExportFile>();

    repository.onExport = () => pending.future;

    final operation = cubit.exportPersonalData();

    await authCubit.invalidateSession(
      expectedGeneration: authCubit.sessionGeneration,
    );

    pending.complete(createExportFile());

    await operation;

    expect(delivery.calls, 0);
    expect(cubit.state.isInvalidated, isTrue);

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await cubit.exportPersonalData();

    expect(repository.calls, 1);
    expect(delivery.calls, 0);
  });

  test('invalidates delivery when the session changes', () async {
    final deliveryStarted = Completer<void>();
    final pendingDelivery = Completer<void>();

    repository.onExport = () async => createExportFile();

    delivery.onDeliver = (isSessionCurrent) async {
      expect(isSessionCurrent(), isTrue);

      deliveryStarted.complete();

      await pendingDelivery.future;

      expect(isSessionCurrent(), isFalse);

      return PersonalExportDeliveryResult.dismissed;
    };

    final operation = cubit.exportPersonalData();

    await deliveryStarted.future;

    expect(cubit.state.isDelivering, isTrue);

    await authCubit.invalidateSession(
      expectedGeneration: authCubit.sessionGeneration,
    );

    pendingDelivery.complete();

    await operation;

    expect(cubit.state.isInvalidated, isTrue);
  });

  test('closing the cubit prevents late file delivery', () async {
    final pending = Completer<PersonalExportFile>();

    repository.onExport = () => pending.future;

    final operation = cubit.exportPersonalData();

    await cubit.close();

    pending.complete(createExportFile());

    await operation;

    expect(delivery.calls, 0);
  });
}
