import 'dart:async';

import 'package:beenaround/features/auth/application/registration_cubit.dart';
import 'package:beenaround/features/auth/application/registration_state.dart';
import 'package:beenaround/features/auth/data/registration_repository.dart';
import 'package:beenaround/features/auth/domain/registration_request.dart';
import 'package:beenaround/features/auth/domain/registration_result.dart';
import 'package:flutter_test/flutter_test.dart';

const registeredUser = RegistrationResult(
  id: '550e8400-e29b-41d4-a716-446655440000',
  username: 'traveller',
  displayName: 'Traveller',
);

class FakeRegistrationRepository implements RegistrationRepository {
  final requests = <RegistrationRequest>[];

  Future<RegistrationResult> Function() onRegister = () async => registeredUser;

  @override
  Future<RegistrationResult> register(RegistrationRequest request) {
    requests.add(request);
    return onRegister();
  }
}

void main() {
  late FakeRegistrationRepository repository;
  late RegistrationCubit cubit;

  setUp(() {
    repository = FakeRegistrationRepository();
    cubit = RegistrationCubit(repository: repository);
  });

  tearDown(() async {
    if (!cubit.isClosed) {
      await cubit.close();
    }
  });

  Future<void> submit({
    String username = 'traveller',
    String password = 'travel-password',
    String confirmPassword = 'travel-password',
    String? email,
    String? displayName,
  }) {
    return cubit.submit(
      username: username,
      password: password,
      confirmPassword: confirmPassword,
      email: email,
      displayName: displayName,
    );
  }

  test('registers with normalized identity and unchanged password', () async {
    await submit(
      username: '  TRAVELLER  ',
      email: '  USER@Example.COM  ',
      displayName: '  Traveller  ',
      password: '  travel-password  ',
      confirmPassword: '  travel-password  ',
    );

    expect(cubit.state.phase, RegistrationPhase.success);
    expect(cubit.state.result, same(registeredUser));

    final request = repository.requests.single;

    expect(request.username, 'traveller');
    expect(request.email, 'user@example.com');
    expect(request.displayName, 'Traveller');
    expect(request.password, '  travel-password  ');
  });

  test('normalizes empty optional fields to null', () async {
    await submit(email: '  ', displayName: '  ');

    expect(repository.requests.single.email, isNull);
    expect(repository.requests.single.displayName, isNull);
  });

  test('rejects invalid input without contacting server', () async {
    await submit(username: 'ab');
    await submit(email: 'invalid');
    await submit(displayName: 'a' * 101);
    await submit(password: 'short', confirmPassword: 'short');
    await submit(confirmPassword: 'different-password');

    expect(repository.requests, isEmpty);
    expect(cubit.state.phase, RegistrationPhase.failure);
    expect(cubit.state.failure, RegistrationFailure.validation);
  });

  test('prevents concurrent and repeated successful submissions', () async {
    final response = Completer<RegistrationResult>();

    repository.onRegister = () => response.future;

    final pendingSubmission = submit();

    expect(cubit.state.isSubmitting, isTrue);

    await submit();

    expect(repository.requests, hasLength(1));

    response.complete(registeredUser);
    await pendingSubmission;

    expect(cubit.state.isSuccess, isTrue);

    await submit();

    expect(repository.requests, hasLength(1));
  });

  test('allows retry after recoverable registration failures', () async {
    const failures = [
      RegistrationFailure.identityConflict,
      RegistrationFailure.validation,
      RegistrationFailure.unavailable,
      RegistrationFailure.unexpected,
    ];

    for (final failure in failures) {
      repository.onRegister = () async {
        throw RegistrationException(failure);
      };

      await submit();

      expect(cubit.state.hasFailure, isTrue);
      expect(cubit.state.failure, failure);
    }

    repository.onRegister = () async => registeredUser;

    await submit();

    expect(cubit.state.isSuccess, isTrue);
    expect(repository.requests, hasLength(failures.length + 1));
  });

  test('blocks further submissions after registration is disabled', () async {
    repository.onRegister = () async {
      throw const RegistrationException(
        RegistrationFailure.registrationDisabled,
      );
    };

    await submit();

    expect(cubit.state.isRegistrationDisabled, isTrue);

    repository.onRegister = () async => registeredUser;

    await submit();

    expect(repository.requests, hasLength(1));
    expect(cubit.state.isRegistrationDisabled, isTrue);
  });

  test('maps unexpected exceptions to safe failure', () async {
    repository.onRegister = () async {
      throw StateError('Unexpected error');
    };

    await submit();

    expect(cubit.state.failure, RegistrationFailure.unexpected);
  });

  test('ignores successful response after disposal', () async {
    final response = Completer<RegistrationResult>();

    repository.onRegister = () => response.future;

    final pendingSubmission = submit();

    await cubit.close();

    response.complete(registeredUser);
    await pendingSubmission;

    expect(cubit.state.isSuccess, isFalse);
  });
}
