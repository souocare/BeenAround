import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/account/data/api_account_repository.dart';
import 'package:beenaround/features/account/domain/account_repository.dart';
import 'package:beenaround/features/account/domain/account_update.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeHttpAdapter implements HttpClientAdapter {
  FakeHttpAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(Object body, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

Map<String, dynamic> accountResponse() => {
  'id': 'user-1',
  'username': 'goncalo',
  'display_name': 'Gonçalo',
  'email': 'goncalo@example.com',
  'is_admin': false,
};

ApiClient createClient(ResponseBody Function(RequestOptions options) handler) {
  final config = ServerConfig.parse('https://travel.example.com')!;

  final dio = Dio();
  dio.httpClientAdapter = FakeHttpAdapter(handler);

  return ApiClient(serverConfig: config, dio: dio);
}

void main() {
  group('ApiAccountRepository', () {
    test('GET account/me returns account information', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/account/me');

        return jsonResponse(accountResponse());
      });

      final repository = ApiAccountRepository(apiClient: client);

      final account = await repository.getAccount();

      expect(account.username, 'goncalo');
      expect(account.displayName, 'Gonçalo');
      expect(account.email, 'goncalo@example.com');
      expect(account.isAdmin, isFalse);
    });

    test('GET supports nullable personal information', () async {
      final client = createClient((options) {
        return jsonResponse({
          ...accountResponse(),
          'display_name': null,
          'email': null,
        });
      });

      final repository = ApiAccountRepository(apiClient: client);

      final account = await repository.getAccount();

      expect(account.displayName, isNull);
      expect(account.email, isNull);
      expect(account.effectiveDisplayName, 'goncalo');
    });

    test('PATCH sends only explicitly updated fields', () async {
      final client = createClient((options) {
        expect(options.method, 'PATCH');
        expect(options.uri.path, '/api/v1/account/me');

        expect(options.data, {'display_name': 'Updated Name'});

        return jsonResponse({
          ...accountResponse(),
          'display_name': 'Updated Name',
        });
      });

      final repository = ApiAccountRepository(apiClient: client);

      const update = AccountUpdate(
        displayName: AccountFieldUpdate.set('Updated Name'),
      );

      final account = await repository.updateAccount(update);

      expect(account.displayName, 'Updated Name');
    });

    test('PATCH supports clearing optional fields', () async {
      final client = createClient((options) {
        expect(options.data, {'display_name': null, 'email': null});

        return jsonResponse({
          ...accountResponse(),
          'display_name': null,
          'email': null,
        });
      });

      final repository = ApiAccountRepository(apiClient: client);

      const update = AccountUpdate(
        displayName: AccountFieldUpdate.clear(),
        email: AccountFieldUpdate.clear(),
      );

      final account = await repository.updateAccount(update);

      expect(account.displayName, isNull);
      expect(account.email, isNull);
    });

    test('POST change-password sends credentials', () async {
      final client = createClient((options) {
        expect(options.method, 'POST');
        expect(options.uri.path, '/api/v1/account/me/change-password');

        expect(options.data, {
          'current_password': 'old-password-123',
          'new_password': 'new-password-456',
        });

        return ResponseBody.fromString('', 204);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await repository.changePassword(
        currentPassword: 'old-password-123',
        newPassword: 'new-password-456',
      );
    });

    test('409 username conflict maps to field error', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Username is already in use.',
        }, statusCode: 409);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.updateAccount(
          const AccountUpdate(username: AccountFieldUpdate.set('taken')),
        ),
        throwsA(
          isA<AccountException>()
              .having(
                (error) => error.failure,
                'failure',
                AccountFailure.conflict,
              )
              .having((error) => error.field, 'field', 'username'),
        ),
      );
    });

    test('409 email conflict maps to field error', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Email is already in use.',
        }, statusCode: 409);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.updateAccount(
          const AccountUpdate(
            email: AccountFieldUpdate.set('taken@example.com'),
          ),
        ),
        throwsA(
          isA<AccountException>()
              .having(
                (error) => error.failure,
                'failure',
                AccountFailure.conflict,
              )
              .having((error) => error.field, 'field', 'email'),
        ),
      );
    });

    test('401 maps to unauthorized', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Authentication required.',
        }, statusCode: 401);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.getAccount(),
        throwsA(
          isA<AccountException>().having(
            (error) => error.failure,
            'failure',
            AccountFailure.unauthorized,
          ),
        ),
      );
    });

    test('422 maps to validation failure', () async {
      final client = createClient((options) {
        return jsonResponse({'detail': []}, statusCode: 422);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.updateAccount(const AccountUpdate()),
        throwsA(
          isA<AccountException>().having(
            (error) => error.failure,
            'failure',
            AccountFailure.validation,
          ),
        ),
      );
    });

    test('400 maps to incorrect current password', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Current password is incorrect.',
        }, statusCode: 400);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.changePassword(
          currentPassword: 'incorrect-password',
          newPassword: 'new-password-456',
        ),
        throwsA(
          isA<AccountException>().having(
            (error) => error.failure,
            'failure',
            AccountFailure.incorrectPassword,
          ),
        ),
      );
    });

    test('503 maps to unavailable', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Service unavailable.',
        }, statusCode: 503);
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.getAccount(),
        throwsA(
          isA<AccountException>().having(
            (error) => error.failure,
            'failure',
            AccountFailure.unavailable,
          ),
        ),
      );
    });

    test('malformed account response maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({'id': 'user-1', 'username': 123});
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.getAccount(),
        throwsA(
          isA<AccountException>().having(
            (error) => error.failure,
            'failure',
            AccountFailure.unexpected,
          ),
        ),
      );
    });

    test('rejects clearing username before HTTP request', () async {
      var requestCount = 0;

      final client = createClient((options) {
        requestCount++;
        return jsonResponse(accountResponse());
      });

      final repository = ApiAccountRepository(apiClient: client);

      await expectLater(
        repository.updateAccount(
          const AccountUpdate(username: AccountFieldUpdate.clear()),
        ),
        throwsA(isA<StateError>()),
      );

      expect(requestCount, 0);
    });
  });
}
