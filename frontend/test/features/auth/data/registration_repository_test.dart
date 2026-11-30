import 'package:beenaround/features/auth/data/registration_repository.dart';
import 'package:beenaround/features/auth/domain/registration_request.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/auth_http_fixture.dart';

void main() {
  const request = RegistrationRequest(
    username: 'traveller',
    password: '  travel-password  ',
    email: 'traveller@example.com',
    displayName: 'Traveller',
  );

  const validResponse = {
    'id': '550e8400-e29b-41d4-a716-446655440000',
    'username': 'traveller',
    'display_name': 'Traveller',
  };

  test('creates an account without authentication credentials', () async {
    final client = createAuthApiClient((options) {
      expect(options.method, 'POST');
      expect(options.uri.path, '/api/v1/auth/register');

      expect(options.data, {
        'username': 'traveller',
        'password': '  travel-password  ',
        'email': 'traveller@example.com',
        'display_name': 'Traveller',
      });

      return jsonResponse(validResponse, statusCode: 201);
    });

    final repository = ApiRegistrationRepository(apiClient: client);
    final result = await repository.register(request);

    expect(result.id, validResponse['id']);
    expect(result.username, 'traveller');
    expect(result.displayName, 'Traveller');
  });

  test('omits optional fields and accepts null display name', () async {
    final client = createAuthApiClient((options) {
      expect(options.data, {
        'username': 'traveller',
        'password': 'travel-password',
      });

      return jsonResponse({
        ...validResponse,
        'display_name': null,
      }, statusCode: 201);
    });

    final repository = ApiRegistrationRepository(apiClient: client);

    final result = await repository.register(
      const RegistrationRequest(
        username: 'traveller',
        password: 'travel-password',
      ),
    );

    expect(result.displayName, isNull);
  });

  test('maps registration HTTP failures', () async {
    const failures = {
      403: RegistrationFailure.registrationDisabled,
      409: RegistrationFailure.identityConflict,
      422: RegistrationFailure.validation,
      503: RegistrationFailure.unavailable,
      500: RegistrationFailure.unexpected,
      401: RegistrationFailure.unexpected,
    };

    for (final entry in failures.entries) {
      final client = createAuthApiClient(
        (_) => jsonResponse({'detail': 'Server error'}, statusCode: entry.key),
      );

      final repository = ApiRegistrationRepository(apiClient: client);

      await expectLater(
        repository.register(request),
        throwsA(
          isA<RegistrationException>().having(
            (error) => error.failure,
            'failure',
            entry.value,
          ),
        ),
      );
    }
  });

  test('rejects malformed successful responses', () async {
    final responses = [
      {...validResponse, 'id': null},
      {...validResponse, 'username': ''},
      {...validResponse, 'display_name': 123},
      {'username': 'traveller'},
    ];

    for (final response in responses) {
      final client = createAuthApiClient(
        (_) => jsonResponse(response, statusCode: 201),
      );

      final repository = ApiRegistrationRepository(apiClient: client);

      await expectLater(
        repository.register(request),
        throwsA(
          isA<RegistrationException>().having(
            (error) => error.failure,
            'failure',
            RegistrationFailure.unexpected,
          ),
        ),
      );
    }
  });

  test('rejects unexpected successful status code', () async {
    final client = createAuthApiClient(
      (_) => jsonResponse(validResponse, statusCode: 200),
    );

    final repository = ApiRegistrationRepository(apiClient: client);

    await expectLater(
      repository.register(request),
      throwsA(
        isA<RegistrationException>().having(
          (error) => error.failure,
          'failure',
          RegistrationFailure.unexpected,
        ),
      ),
    );
  });

  test('does not retry registration after connection failure', () async {
    var requests = 0;

    final client = createAuthApiClient((options) {
      requests++;

      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });

    final repository = ApiRegistrationRepository(apiClient: client);

    await expectLater(
      repository.register(request),
      throwsA(
        isA<RegistrationException>().having(
          (error) => error.failure,
          'failure',
          RegistrationFailure.unavailable,
        ),
      ),
    );

    expect(requests, 1);
  });
}
