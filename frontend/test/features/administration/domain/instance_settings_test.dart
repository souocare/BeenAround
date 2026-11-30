import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> settingsJson({
  String instanceName = 'BeenAround',
  String? instanceDescription = 'Our travel adventures.',
  bool allowPublicRegistration = false,
  String createdAt = '2026-11-28T10:00:00Z',
  String updatedAt = '2026-11-29T15:30:00Z',
}) {
  return {
    'instance_name': instanceName,
    'instance_description': instanceDescription,
    'allow_public_registration': allowPublicRegistration,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };
}

void main() {
  group('InstanceSettings', () {
    test('parses a complete settings response', () {
      final settings = InstanceSettings.fromJson(settingsJson());

      expect(settings.instanceName, 'BeenAround');
      expect(settings.instanceDescription, 'Our travel adventures.');
      expect(settings.allowPublicRegistration, isFalse);
      expect(settings.createdAt, DateTime.utc(2026, 11, 28, 10));
      expect(settings.updatedAt, DateTime.utc(2026, 11, 29, 15, 30));
      expect(settings.createdAt.isUtc, isTrue);
      expect(settings.updatedAt.isUtc, isTrue);
    });

    test('accepts a null description', () {
      final settings = InstanceSettings.fromJson(
        settingsJson(instanceDescription: null),
      );

      expect(settings.instanceDescription, isNull);
    });

    test('accepts enabled public registration', () {
      final settings = InstanceSettings.fromJson(
        settingsJson(allowPublicRegistration: true),
      );

      expect(settings.allowPublicRegistration, isTrue);
    });

    test('preserves custom instance identity', () {
      final settings = InstanceSettings.fromJson(
        settingsJson(
          instanceName: 'As nossas viagens 🌍',
          instanceDescription: 'Portugal\nJapan\nNew Zealand',
        ),
      );

      expect(settings.instanceName, 'As nossas viagens 🌍');
      expect(settings.instanceDescription, 'Portugal\nJapan\nNew Zealand');
    });

    test('normalizes timezone offsets to UTC', () {
      final settings = InstanceSettings.fromJson(
        settingsJson(
          createdAt: '2026-11-28T12:00:00+02:00',
          updatedAt: '2026-11-29T10:30:00-05:00',
        ),
      );

      expect(settings.createdAt, DateTime.utc(2026, 11, 28, 10));
      expect(settings.updatedAt, DateTime.utc(2026, 11, 29, 15, 30));
      expect(settings.createdAt.isUtc, isTrue);
      expect(settings.updatedAt.isUtc, isTrue);
    });

    test('accepts fractional timestamp precision', () {
      final settings = InstanceSettings.fromJson(
        settingsJson(createdAt: '2026-11-28T10:00:00.123456Z'),
      );

      expect(
        settings.createdAt,
        DateTime.utc(2026, 11, 28, 10, 0, 0, 123, 456),
      );
    });

    test('ignores unknown response fields', () {
      final json = settingsJson()..['future_setting'] = {'enabled': true};

      final settings = InstanceSettings.fromJson(json);

      expect(settings.instanceName, 'BeenAround');
      expect(settings.allowPublicRegistration, isFalse);
    });

    test('does not retain mutable response data', () {
      final json = settingsJson();

      final settings = InstanceSettings.fromJson(json);

      json['instance_name'] = 'Changed';
      json['instance_description'] = null;
      json['allow_public_registration'] = true;

      expect(settings.instanceName, 'BeenAround');
      expect(settings.instanceDescription, 'Our travel adventures.');
      expect(settings.allowPublicRegistration, isFalse);
    });

    group('required fields', () {
      for (final field in [
        'instance_name',
        'instance_description',
        'allow_public_registration',
        'created_at',
        'updated_at',
      ]) {
        test('rejects missing $field', () {
          final json = settingsJson()..remove(field);

          expect(() => InstanceSettings.fromJson(json), throwsFormatException);
        });
      }
    });

    group('invalid field types', () {
      final cases = <String, List<Object?>>{
        'instance_name': [null, 123, true, <String>[], <String, dynamic>{}],
        'instance_description': [123, true, <String>[], <String, dynamic>{}],
        'allow_public_registration': [
          null,
          0,
          1,
          'true',
          'false',
          <String>[],
          <String, dynamic>{},
        ],
        'created_at': [null, 123, true, <String>[]],
        'updated_at': [null, 123, true, <String>[]],
      };

      for (final entry in cases.entries) {
        for (var index = 0; index < entry.value.length; index++) {
          final value = entry.value[index];

          test('rejects ${entry.key} with invalid value $index', () {
            final json = settingsJson()..[entry.key] = value;

            expect(
              () => InstanceSettings.fromJson(json),
              throwsFormatException,
            );
          });
        }
      }
    });

    group('invalid timestamps', () {
      for (final field in ['created_at', 'updated_at']) {
        for (final value in [
          '',
          'not-a-timestamp',
          '2026-11-28',
          '2026-11-28T10:00:00',
          '2026-11-28T10:00:00.123456',
        ]) {
          test('rejects $field with value "$value"', () {
            final json = settingsJson()..[field] = value;

            expect(
              () => InstanceSettings.fromJson(json),
              throwsFormatException,
            );
          });
        }
      }
    });
  });
}
