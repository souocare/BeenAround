import 'dart:async';

import 'package:beenaround/features/auth/application/public_instance_cubit.dart';
import 'package:beenaround/features/auth/application/public_instance_state.dart';
import 'package:beenaround/features/auth/data/public_instance_repository.dart';
import 'package:beenaround/features/auth/domain/public_instance_info.dart';
import 'package:flutter_test/flutter_test.dart';

const enabledInfo = PublicInstanceInfo(
  instanceName: 'Travel Club',
  instanceDescription: 'Our travel history.',
  registrationEnabled: true,
);

const disabledInfo = PublicInstanceInfo(
  instanceName: 'Travel Club',
  instanceDescription: 'Our travel history.',
  registrationEnabled: false,
);

class FakePublicInstanceRepository implements PublicInstanceRepository {
  int calls = 0;

  Future<PublicInstanceInfo> Function() onGetInfo = () async => enabledInfo;

  @override
  Future<PublicInstanceInfo> getInfo() {
    calls++;
    return onGetInfo();
  }
}

void main() {
  late FakePublicInstanceRepository repository;
  late PublicInstanceCubit cubit;

  setUp(() {
    repository = FakePublicInstanceRepository();
    cubit = PublicInstanceCubit(repository: repository);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }
  });

  test('initial state uses fallback identity and disables registration', () {
    expect(cubit.state.phase, PublicInstancePhase.initial);
    expect(cubit.state.instanceName, 'BeenAround');
    expect(cubit.state.instanceDescription, isNull);
    expect(cubit.state.registrationEnabled, isFalse);
  });

  test('loads confirmed instance information', () async {
    await cubit.load();

    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.instanceName, 'Travel Club');
    expect(cubit.state.instanceDescription, 'Our travel history.');
    expect(cubit.state.registrationEnabled, isTrue);
    expect(repository.calls, 1);
  });

  test('refresh updates registration policy', () async {
    await cubit.load();

    repository.onGetInfo = () async => disabledInfo;

    await cubit.refresh();

    expect(cubit.state.isReady, isTrue);
    expect(cubit.state.registrationEnabled, isFalse);
    expect(repository.calls, 2);
  });

  test('failed initial load keeps registration disabled', () async {
    repository.onGetInfo = () async {
      throw const PublicInstanceException(PublicInstanceFailure.unavailable);
    };

    await cubit.load();

    expect(cubit.state.hasFailure, isTrue);
    expect(cubit.state.failure, PublicInstanceFailure.unavailable);
    expect(cubit.state.instanceName, 'BeenAround');
    expect(cubit.state.registrationEnabled, isFalse);
  });

  test('failed refresh preserves identity but disables registration', () async {
    await cubit.load();

    repository.onGetInfo = () async {
      throw const PublicInstanceException(PublicInstanceFailure.unavailable);
    };

    await cubit.refresh();

    expect(cubit.state.hasFailure, isTrue);
    expect(cubit.state.instanceName, 'Travel Club');
    expect(cubit.state.registrationEnabled, isFalse);
  });

  test('prevents concurrent loads', () async {
    final response = Completer<PublicInstanceInfo>();

    repository.onGetInfo = () => response.future;

    final firstLoad = cubit.load();

    expect(cubit.state.isLoading, isTrue);
    expect(cubit.state.registrationEnabled, isFalse);

    await cubit.load();

    expect(repository.calls, 1);

    response.complete(enabledInfo);
    await firstLoad;

    expect(cubit.state.registrationEnabled, isTrue);
  });

  test(
    'invalidated availability cannot be restored by stale response',
    () async {
      final response = Completer<PublicInstanceInfo>();

      repository.onGetInfo = () => response.future;

      final pendingLoad = cubit.load();

      cubit.invalidateRegistrationAvailability();

      expect(cubit.state.registrationEnabled, isFalse);

      repository.onGetInfo = () async => disabledInfo;

      await cubit.refresh();

      response.complete(enabledInfo);
      await pendingLoad;

      expect(cubit.state.info, same(disabledInfo));
      expect(cubit.state.registrationEnabled, isFalse);
    },
  );

  test('ignores response after disposal', () async {
    final response = Completer<PublicInstanceInfo>();

    repository.onGetInfo = () => response.future;

    final pendingLoad = cubit.load();

    await cubit.close();

    response.complete(enabledInfo);
    await pendingLoad;

    expect(cubit.state.registrationEnabled, isFalse);
  });
}
