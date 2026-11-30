import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_update_request.dart';
import 'package:flutter_test/flutter_test.dart';

InstanceSettings originalSettings({
  String instanceName = 'BeenAround',
  String? instanceDescription = 'Our travel adventures.',
  bool allowPublicRegistration = false,
}) {
  return InstanceSettings(
    instanceName: instanceName,
    instanceDescription: instanceDescription,
    allowPublicRegistration: allowPublicRegistration,
    createdAt: DateTime.utc(2026, 11, 28),
    updatedAt: DateTime.utc(2026, 11, 29),
  );
}

void main() {
  group('InstanceSettingsUpdateRequest', () {
    group('serialization', () {
      test('serializes an empty update', () {
        const request = InstanceSettingsUpdateRequest();

        expect(request.toJson(), isEmpty);
        expect(request.isEmpty, isTrue);
        expect(request.isNotEmpty, isFalse);
      });

      test('serializes an instance name update', () {
        const request = InstanceSettingsUpdateRequest(
          instanceName: 'Our Travel Adventures',
        );

        expect(request.toJson(), {'instance_name': 'Our Travel Adventures'});

        expect(request.isEmpty, isFalse);
        expect(request.isNotEmpty, isTrue);
      });

      test('serializes a description update', () {
        const request = InstanceSettingsUpdateRequest(
          instanceDescription: 'Exploring the world.',
          includeInstanceDescription: true,
        );

        expect(request.toJson(), {
          'instance_description': 'Exploring the world.',
        });

        expect(request.isEmpty, isFalse);
      });

      test('serializes explicit description removal', () {
        const request = InstanceSettingsUpdateRequest(
          includeInstanceDescription: true,
        );

        expect(request.toJson(), {'instance_description': null});

        expect(request.isEmpty, isFalse);
        expect(request.isNotEmpty, isTrue);
      });

      test('omits an unchanged description', () {
        const request = InstanceSettingsUpdateRequest(instanceName: 'Travel');

        expect(request.toJson().containsKey('instance_description'), isFalse);
      });

      test('serializes enabled registration', () {
        const request = InstanceSettingsUpdateRequest(
          allowPublicRegistration: true,
        );

        expect(request.toJson(), {'allow_public_registration': true});

        expect(request.isEmpty, isFalse);
      });

      test('serializes explicitly disabled registration', () {
        const request = InstanceSettingsUpdateRequest(
          allowPublicRegistration: false,
        );

        expect(request.toJson(), {'allow_public_registration': false});

        expect(request.isEmpty, isFalse);
      });

      test('serializes all updated fields', () {
        const request = InstanceSettingsUpdateRequest(
          instanceName: 'Travel',
          instanceDescription: 'Our adventures.',
          includeInstanceDescription: true,
          allowPublicRegistration: true,
        );

        expect(request.toJson(), {
          'instance_name': 'Travel',
          'instance_description': 'Our adventures.',
          'allow_public_registration': true,
        });
      });

      test('preserves explicit null and false together', () {
        const request = InstanceSettingsUpdateRequest(
          includeInstanceDescription: true,
          allowPublicRegistration: false,
        );

        expect(request.toJson(), {
          'instance_description': null,
          'allow_public_registration': false,
        });
      });

      test('does not serialize read-only fields', () {
        const request = InstanceSettingsUpdateRequest(
          instanceName: 'Travel',
          allowPublicRegistration: true,
        );

        final json = request.toJson();

        expect(json.containsKey('id'), isFalse);
        expect(json.containsKey('created_at'), isFalse);
        expect(json.containsKey('updated_at'), isFalse);
        expect(json.containsKey('registration_enabled'), isFalse);
        expect(json.containsKey('includeInstanceDescription'), isFalse);
      });

      test('returns an independent JSON map on each call', () {
        const request = InstanceSettingsUpdateRequest(instanceName: 'Travel');

        final first = request.toJson();
        first['instance_name'] = 'Modified';

        expect(request.toJson(), {'instance_name': 'Travel'});
      });

      test('rejects a description without explicit inclusion', () {
        expect(
          () => InstanceSettingsUpdateRequest(
            instanceDescription: 'Unexpected description',
          ),
          throwsAssertionError,
        );
      });
    });

    group('fromChanges', () {
      test('produces an empty update when nothing changed', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: original.instanceDescription,
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.isEmpty, isTrue);
        expect(request.toJson(), isEmpty);
      });

      test('produces an empty update for an unchanged null description', () {
        final original = originalSettings(instanceDescription: null);

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: null,
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.isEmpty, isTrue);
        expect(request.includeInstanceDescription, isFalse);
        expect(request.toJson(), isEmpty);
      });

      test('includes only a changed instance name', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: 'New Instance Name',
          instanceDescription: original.instanceDescription,
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.toJson(), {'instance_name': 'New Instance Name'});
      });

      test('includes only a changed description', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: 'A new description.',
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.toJson(), {
          'instance_description': 'A new description.',
        });
      });

      test('includes a newly added description', () {
        final original = originalSettings(instanceDescription: null);

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: 'Our travels.',
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.toJson(), {'instance_description': 'Our travels.'});
      });

      test('includes explicit description removal', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: null,
          allowPublicRegistration: original.allowPublicRegistration,
        );

        expect(request.includeInstanceDescription, isTrue);

        expect(request.toJson(), {'instance_description': null});
      });

      test('includes only enabled registration', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: original.instanceDescription,
          allowPublicRegistration: true,
        );

        expect(request.toJson(), {'allow_public_registration': true});
      });

      test('includes only disabled registration', () {
        final original = originalSettings(allowPublicRegistration: true);

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: original.instanceName,
          instanceDescription: original.instanceDescription,
          allowPublicRegistration: false,
        );

        expect(request.toJson(), {'allow_public_registration': false});
      });

      test('omits unchanged enabled registration', () {
        final original = originalSettings(allowPublicRegistration: true);

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: 'New Name',
          instanceDescription: original.instanceDescription,
          allowPublicRegistration: true,
        );

        expect(request.toJson(), {'instance_name': 'New Name'});
      });

      test('includes multiple changed fields', () {
        final original = originalSettings();

        final request = InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: 'New Name',
          instanceDescription: 'New description',
          allowPublicRegistration: true,
        );

        expect(request.toJson(), {
          'instance_name': 'New Name',
          'instance_description': 'New description',
          'allow_public_registration': true,
        });
      });

      test('does not modify the original settings snapshot', () {
        final original = originalSettings();

        InstanceSettingsUpdateRequest.fromChanges(
          original: original,
          instanceName: 'New Name',
          instanceDescription: null,
          allowPublicRegistration: true,
        );

        expect(original.instanceName, 'BeenAround');
        expect(original.instanceDescription, 'Our travel adventures.');
        expect(original.allowPublicRegistration, isFalse);
        expect(original.createdAt, DateTime.utc(2026, 11, 28));
        expect(original.updatedAt, DateTime.utc(2026, 11, 29));
      });
    });
  });
}
