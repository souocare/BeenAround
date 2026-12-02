import 'package:beenaround/features/auth/data/public_instance_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/auth_http_fixture.dart';

void main() {
  const validResponse = {
    'instance_name': 'Travel Club',
    'instance_description': 'Our travel history.',
    'registration_enabled': true,
    'server_version': '0.1.0',
    'api_version': 'v1',
  };

  test('loads public instance information', () async {
    final client = createAuthApiClient((options) {
      expect(options.method, 'GET');
      expect(options.uri.path, '/api/v1/instance');

      return jsonResponse(validResponse);
    });

    final repository = ApiPublicInstanceRepository(apiClient: client);
    final info = await repository.getInfo();

    expect(info.instanceName, 'Travel Club');
    expect(info.instanceDescription, 'Our travel history.');
    expect(info.registrationEnabled, isTrue);
    expect(info.serverVersion, '0.1.0');
    expect(info.apiVersion, 'v1');
  });

  test('accepts disabled registration and null description', () async {
    final client = createAuthApiClient(
      (_) => jsonResponse({
        ...validResponse,
        'instance_description': null,
        'registration_enabled': false,
        'server_version': null,
        'api_version': null,
      }),
    );

    final repository = ApiPublicInstanceRepository(apiClient: client);
    final info = await repository.getInfo();

    expect(info.instanceDescription, isNull);
    expect(info.registrationEnabled, isFalse);
    expect(info.serverVersion, isNull);
    expect(info.apiVersion, isNull);
  });

  test('rejects malformed public information', () async {
    final responses = [
      {...validResponse, 'instance_name': ''},
      {...validResponse, 'instance_description': 123},
      {...validResponse, 'registration_enabled': 'true'},
      {'instance_name': 'Travel Club'},
      {...validResponse, 'server_version': 123},
      {...validResponse, 'api_version': ''},
    ];

    for (final response in responses) {
      final client = createAuthApiClient((_) => jsonResponse(response));

      final repository = ApiPublicInstanceRepository(apiClient: client);

      await expectLater(
        repository.getInfo(),
        throwsA(
          isA<PublicInstanceException>().having(
            (error) => error.failure,
            'failure',
            PublicInstanceFailure.unexpected,
          ),
        ),
      );
    }
  });

  test('maps HTTP failures', () async {
    const failures = {
      503: PublicInstanceFailure.unavailable,
      404: PublicInstanceFailure.unexpected,
      500: PublicInstanceFailure.unexpected,
    };

    for (final entry in failures.entries) {
      final client = createAuthApiClient(
        (_) => jsonResponse({'detail': 'Server error'}, statusCode: entry.key),
      );

      final repository = ApiPublicInstanceRepository(apiClient: client);

      await expectLater(
        repository.getInfo(),
        throwsA(
          isA<PublicInstanceException>().having(
            (error) => error.failure,
            'failure',
            entry.value,
          ),
        ),
      );
    }
  });

  test('maps connection failure to unavailable', () async {
    final client = createAuthApiClient((options) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    });

    final repository = ApiPublicInstanceRepository(apiClient: client);

    await expectLater(
      repository.getInfo(),
      throwsA(
        isA<PublicInstanceException>().having(
          (error) => error.failure,
          'failure',
          PublicInstanceFailure.unavailable,
        ),
      ),
    );
  });
}
