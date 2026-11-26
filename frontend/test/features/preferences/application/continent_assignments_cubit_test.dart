import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/preferences/application/continent_assignments_cubit.dart';
import 'package:beenaround/features/preferences/application/continent_assignments_state.dart';
import 'package:beenaround/features/preferences/domain/continent_assignment.dart';
import 'package:beenaround/features/preferences/domain/continent_assignments_failure.dart';
import 'package:beenaround/features/preferences/domain/continent_assignments_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const secondUser = AuthenticatedUser(
  id: 'user-2',
  username: 'anotheruser',
  displayName: 'Another User',
  isAdmin: false,
);

ContinentAssignment makeAssignment({
  String countryCode = 'TR',
  String countryName = 'Türkiye',
  String defaultContinent = 'Asia',
  String effectiveContinent = 'Asia',
}) {
  return ContinentAssignment.fromJson({
    'country_code': countryCode,
    'country_name': countryName,
    'default_continent': defaultContinent,
    'effective_continent': effectiveContinent,
    'allowed_continents': ['Asia', 'Europe'],
    'is_overridden': effectiveContinent != defaultContinent,
  });
}

List<ContinentAssignment> defaultAssignments() {
  return [
    makeAssignment(),
    makeAssignment(
      countryCode: 'RU',
      countryName: 'Russian Federation',
      defaultContinent: 'Europe',
      effectiveContinent: 'Europe',
    ),
  ];
}

class FakeContinentAssignmentsRepository
    implements ContinentAssignmentsRepository {
  Future<List<ContinentAssignment>> Function()? onGet;

  Future<ContinentAssignment> Function({
    required String countryCode,
    required String continent,
  })?
  onSet;

  Future<ContinentAssignment> Function({required String countryCode})? onReset;

  int getCalls = 0;
  int setCalls = 0;
  int resetCalls = 0;

  @override
  Future<List<ContinentAssignment>> getAssignments() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('GET handler not configured.');
    }

    return handler();
  }

  @override
  Future<ContinentAssignment> setAssignment({
    required String countryCode,
    required String continent,
  }) {
    setCalls++;

    final handler = onSet;

    if (handler == null) {
      throw UnimplementedError('SET handler not configured.');
    }

    return handler(countryCode: countryCode, continent: continent);
  }

  @override
  Future<ContinentAssignment> resetAssignment({required String countryCode}) {
    resetCalls++;

    final handler = onReset;

    if (handler == null) {
      throw UnimplementedError('RESET handler not configured.');
    }

    return handler(countryCode: countryCode);
  }
}

class FakeSessionRepository implements SessionRepository {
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
  late FakeContinentAssignmentsRepository repository;
  late AuthCubit authCubit;
  late ContinentAssignmentsCubit cubit;

  setUp(() async {
    repository = FakeContinentAssignmentsRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = ContinentAssignmentsCubit(
      repository: repository,
      authCubit: authCubit,
    );
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }

    await authCubit.close();
  });

  test('starts without assignments', () {
    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
    expect(cubit.state.isSaving, isFalse);
  });
  test('loads assignments successfully', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    expect(cubit.state.phase, ContinentAssignmentsPhase.ready);
    expect(cubit.state.assignments, hasLength(2));

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(repository.getCalls, 1);
  });
  test('loading failure exposes typed error', () async {
    repository.onGet = () async {
      throw const ContinentAssignmentsException(
        ContinentAssignmentsFailure.unavailable,
      );
    };

    await cubit.loadAssignments();

    expect(cubit.state.phase, ContinentAssignmentsPhase.failure);

    expect(cubit.state.failure, ContinentAssignmentsFailure.unavailable);

    expect(cubit.state.assignments, isEmpty);
  });
  test('loading can be retried after failure', () async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        throw const ContinentAssignmentsException(
          ContinentAssignmentsFailure.unavailable,
        );
      }

      return defaultAssignments();
    };

    await cubit.loadAssignments();

    expect(cubit.state.phase, ContinentAssignmentsPhase.failure);

    await cubit.loadAssignments();

    expect(cubit.state.phase, ContinentAssignmentsPhase.ready);
    expect(cubit.state.assignments, hasLength(2));
    expect(repository.getCalls, 2);
  });
  test('set assignment uses server-confirmed response', () async {
    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) async {
      expect(countryCode, 'TR');
      expect(continent, 'Europe');

      return makeAssignment(effectiveContinent: 'Europe');
    };

    await cubit.loadAssignments();

    await cubit.setAssignment(countryCode: 'TR', continent: 'Europe');

    expect(repository.setCalls, 1);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');

    expect(cubit.state.assignmentFor('TR')?.isOverridden, isTrue);

    // Other countries remain unchanged.
    expect(cubit.state.assignmentFor('RU')?.effectiveContinent, 'Europe');

    expect(cubit.state.isSaving, isFalse);
  });
  test('unchanged assignment skips repository update', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    await cubit.setAssignment(countryCode: 'TR', continent: 'Asia');

    expect(repository.setCalls, 0);
  });
  test('assignment update waits for server confirmation', () async {
    final pending = Completer<ContinentAssignment>();

    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) {
      return pending.future;
    };

    await cubit.loadAssignments();

    final operation = cubit.setAssignment(
      countryCode: 'TR',
      continent: 'Europe',
    );

    expect(cubit.state.isSaving, isTrue);
    expect(cubit.state.savingCountryCode, 'TR');

    // The confirmed value must remain unchanged.
    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    pending.complete(makeAssignment(effectiveContinent: 'Europe'));

    await operation;

    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.savingCountryCode, isNull);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Europe');
  });
  test('failed update preserves confirmed assignments', () async {
    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) async {
      throw const ContinentAssignmentsException(
        ContinentAssignmentsFailure.unavailable,
      );
    };

    await cubit.loadAssignments();

    await cubit.setAssignment(countryCode: 'TR', continent: 'Europe');

    expect(cubit.state.phase, ContinentAssignmentsPhase.ready);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(cubit.state.actionFailure, ContinentAssignmentsFailure.unavailable);

    expect(cubit.state.isSaving, isFalse);
  });
  test('reset assignment restores default continent', () async {
    repository.onGet = () async => [
      makeAssignment(effectiveContinent: 'Europe'),
    ];

    repository.onReset = ({required countryCode}) async {
      expect(countryCode, 'TR');

      return makeAssignment();
    };

    await cubit.loadAssignments();

    await cubit.resetAssignment(countryCode: 'TR');

    expect(repository.resetCalls, 1);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(cubit.state.assignmentFor('TR')?.isOverridden, isFalse);
  });
  test('reset skips assignment already at default', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    await cubit.resetAssignment(countryCode: 'TR');

    expect(repository.resetCalls, 0);
  });
  test('concurrent mutations are blocked', () async {
    final pending = Completer<ContinentAssignment>();

    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) {
      return pending.future;
    };

    await cubit.loadAssignments();

    final first = cubit.setAssignment(countryCode: 'TR', continent: 'Europe');

    expect(cubit.state.isSaving, isTrue);

    await cubit.setAssignment(countryCode: 'RU', continent: 'Asia');

    expect(repository.setCalls, 1);

    pending.complete(makeAssignment(effectiveContinent: 'Europe'));

    await first;

    expect(cubit.state.isSaving, isFalse);
  });
  test('logout clears continent assignments', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    expect(cubit.state.assignments, isNotEmpty);

    await authCubit.logout();

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
  });
  test('switching users clears assignments', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
  });
  test('new login for same user clears previous assignments', () async {
    repository.onGet = () async => defaultAssignments();

    await cubit.loadAssignments();

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
  });
  test('stale load cannot overwrite new authentication', () async {
    final pending = Completer<List<ContinentAssignment>>();

    repository.onGet = () => pending.future;

    final operation = cubit.loadAssignments();

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    pending.complete(defaultAssignments());

    await operation;

    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
  });
  test('stale update cannot overwrite new authentication', () async {
    final pending = Completer<ContinentAssignment>();

    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) =>
        pending.future;

    await cubit.loadAssignments();

    final operation = cubit.setAssignment(
      countryCode: 'TR',
      continent: 'Europe',
    );

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    pending.complete(makeAssignment(effectiveContinent: 'Europe'));

    await operation;

    expect(cubit.state.phase, ContinentAssignmentsPhase.initial);
    expect(cubit.state.assignments, isEmpty);
  });
  test('rejects server response for another country', () async {
    repository.onGet = () async => defaultAssignments();

    repository.onSet = ({required countryCode, required continent}) async {
      return makeAssignment(
        countryCode: 'RU',
        countryName: 'Russian Federation',
        defaultContinent: 'Europe',
        effectiveContinent: 'Asia',
      );
    };

    await cubit.loadAssignments();

    await cubit.setAssignment(countryCode: 'TR', continent: 'Europe');

    expect(cubit.state.actionFailure, ContinentAssignmentsFailure.unexpected);

    expect(cubit.state.assignmentFor('TR')?.effectiveContinent, 'Asia');

    expect(cubit.state.assignmentFor('RU')?.effectiveContinent, 'Europe');
  });
  test('cannot mutate before assignments are loaded', () async {
    await cubit.setAssignment(countryCode: 'TR', continent: 'Europe');

    await cubit.resetAssignment(countryCode: 'TR');

    expect(repository.setCalls, 0);
    expect(repository.resetCalls, 0);
  });
  test('pending load is ignored after cubit closes', () async {
    final pending = Completer<List<ContinentAssignment>>();

    repository.onGet = () => pending.future;

    final operation = cubit.loadAssignments();

    await cubit.close();

    pending.complete(defaultAssignments());

    await operation;

    expect(cubit.isClosed, isTrue);
  });
}
