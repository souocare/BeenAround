import 'dart:convert';
import 'dart:typed_data';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/core/network/api_client.dart';
import 'package:beenaround/features/preferences/data/api_continent_assignments_repository.dart';
import 'package:beenaround/features/preferences/domain/continent_assignments_failure.dart';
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

Map<String, dynamic> assignmentResponse({String effectiveContinent = 'Asia'}) {
  return {
    'country_code': 'TR',
    'country_name': 'Türkiye',
    'default_continent': 'Asia',
    'effective_continent': effectiveContinent,
    'allowed_continents': ['Asia', 'Europe'],
    'is_overridden': effectiveContinent != 'Asia',
  };
}

ApiClient createClient(ResponseBody Function(RequestOptions options) handler) {
  final config = ServerConfig.parse('https://travel.example.com')!;

  final dio = Dio();

  dio.httpClientAdapter = FakeHttpAdapter(handler);

  return ApiClient(serverConfig: config, dio: dio);
}

void main() {
  group('ApiContinentAssignmentsRepository', () {
    test('GET parses assignments', () async {
      final client = createClient((options) {
        expect(options.method, 'GET');
        expect(options.uri.path, '/api/v1/account/continent-assignments');

        return jsonResponse({
          'items': [
            assignmentResponse(),
            assignmentResponse(effectiveContinent: 'Europe'),
          ],
        });
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      final assignments = await repository.getAssignments();

      expect(assignments, hasLength(2));
      expect(assignments.first.effectiveContinent, 'Asia');
      expect(assignments.last.effectiveContinent, 'Europe');
      expect(assignments.last.isOverridden, isTrue);
    });

    test('PUT sends continent and parses confirmed response', () async {
      final client = createClient((options) {
        expect(options.method, 'PUT');
        expect(options.uri.path, '/api/v1/account/continent-assignments/TR');
        expect(options.data, {'continent': 'Europe'});

        return jsonResponse(assignmentResponse(effectiveContinent: 'Europe'));
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      final assignment = await repository.setAssignment(
        countryCode: 'TR',
        continent: 'Europe',
      );

      expect(assignment.effectiveContinent, 'Europe');
      expect(assignment.isOverridden, isTrue);
    });

    test('DELETE restores the catalog default', () async {
      final client = createClient((options) {
        expect(options.method, 'DELETE');
        expect(options.uri.path, '/api/v1/account/continent-assignments/TR');

        return jsonResponse(assignmentResponse());
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      final assignment = await repository.resetAssignment(countryCode: 'TR');

      expect(assignment.effectiveContinent, 'Asia');
      expect(assignment.isOverridden, isFalse);
    });

    test('404 maps to notFound', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Configurable country not found.',
        }, statusCode: 404);
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      await expectLater(
        repository.setAssignment(countryCode: 'PT', continent: 'Europe'),
        throwsA(
          isA<ContinentAssignmentsException>().having(
            (error) => error.failure,
            'failure',
            ContinentAssignmentsFailure.notFound,
          ),
        ),
      );
    });

    test('422 maps to validation', () async {
      final client = createClient((options) {
        return jsonResponse({
          'detail': 'Continent not allowed.',
        }, statusCode: 422);
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      await expectLater(
        repository.setAssignment(countryCode: 'TR', continent: 'Oceania'),
        throwsA(
          isA<ContinentAssignmentsException>().having(
            (error) => error.failure,
            'failure',
            ContinentAssignmentsFailure.validation,
          ),
        ),
      );
    });

    test('malformed response maps to unexpected', () async {
      final client = createClient((options) {
        return jsonResponse({'items': 'invalid'});
      });

      final repository = ApiContinentAssignmentsRepository(apiClient: client);

      await expectLater(
        repository.getAssignments(),
        throwsA(
          isA<ContinentAssignmentsException>().having(
            (error) => error.failure,
            'failure',
            ContinentAssignmentsFailure.unexpected,
          ),
        ),
      );
    });
  });
}
