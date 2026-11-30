import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_draft.dart';
import 'package:flutter_test/flutter_test.dart';

InstanceSettings createSettings({
  String instanceName = 'BeenAround',
  String? instanceDescription = 'Our travel history.',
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
  late InstanceSettings original;
  late InstanceSettingsDraft draft;

  setUp(() {
    original = createSettings();
    draft = InstanceSettingsDraft.fromSettings(original);
  });

  group('InstanceSettingsDraft', () {
    group('fromSettings', () {
      test('copies confirmed configuration', () {
        expect(draft.instanceName, original.instanceName);
        expect(draft.instanceDescription, original.instanceDescription);
        expect(draft.allowPublicRegistration, isFalse);
      });

      test('represents a null description as an empty string', () {
        final settings = createSettings(instanceDescription: null);
        final edited = InstanceSettingsDraft.fromSettings(settings);

        expect(edited.instanceDescription, isEmpty);
        expect(edited.normalizedDescription, isNull);
        expect(edited.hasChanges(settings), isFalse);
      });

      test('preserves enabled registration', () {
        final settings = createSettings(allowPublicRegistration: true);

        final edited = InstanceSettingsDraft.fromSettings(settings);

        expect(edited.allowPublicRegistration, isTrue);
        expect(edited.hasChanges(settings), isFalse);
      });
    });

    group('normalization', () {
      test('preserves raw name while exposing normalized name', () {
        final edited = draft.copyWith(instanceName: '  Travel Together  ');

        expect(edited.instanceName, '  Travel Together  ');
        expect(edited.normalizedName, 'Travel Together');
      });

      test('preserves raw multiline description', () {
        final edited = draft.copyWith(instanceDescription: ' First\r\nSecond ');

        expect(edited.instanceDescription, ' First\r\nSecond ');
        expect(edited.normalizedDescription, 'First\nSecond');
      });

      test('normalizes whitespace-only description to null', () {
        final edited = draft.copyWith(instanceDescription: ' \t\r\n ');

        expect(edited.normalizedDescription, isNull);
      });
    });

    group('validation', () {
      test('accepts a valid draft', () {
        expect(draft.nameError, isNull);
        expect(draft.descriptionError, isNull);
        expect(draft.isValid, isTrue);
      });

      test('rejects an empty name', () {
        final edited = draft.copyWith(instanceName: '');

        expect(edited.nameError, isNotNull);
        expect(edited.descriptionError, isNull);
        expect(edited.isValid, isFalse);
      });

      test('rejects an invalid description', () {
        final edited = draft.copyWith(instanceDescription: 'a' * 501);

        expect(edited.nameError, isNull);
        expect(edited.descriptionError, isNotNull);
        expect(edited.isValid, isFalse);
      });

      test('exposes errors for both invalid fields', () {
        final edited = draft.copyWith(
          instanceName: '',
          instanceDescription: 'a' * 501,
        );

        expect(edited.nameError, isNotNull);
        expect(edited.descriptionError, isNotNull);
        expect(edited.isValid, isFalse);
      });

      test('accepts an empty optional description', () {
        final edited = draft.copyWith(instanceDescription: '');

        expect(edited.descriptionError, isNull);
        expect(edited.isValid, isTrue);
      });
    });

    group('change detection', () {
      test('detects no changes in a new draft', () {
        expect(draft.hasChanges(original), isFalse);
      });

      test('detects a changed name', () {
        final edited = draft.copyWith(instanceName: 'Travel Together');

        expect(edited.hasChanges(original), isTrue);
      });

      test('detects a changed description', () {
        final edited = draft.copyWith(
          instanceDescription: 'Updated description.',
        );

        expect(edited.hasChanges(original), isTrue);
      });

      test('detects a removed description', () {
        final edited = draft.copyWith(instanceDescription: '');

        expect(edited.hasChanges(original), isTrue);
      });

      test('detects a changed registration policy', () {
        final edited = draft.copyWith(allowPublicRegistration: true);

        expect(edited.hasChanges(original), isTrue);
      });

      test('ignores surrounding name whitespace', () {
        final edited = draft.copyWith(instanceName: '  BeenAround  ');

        expect(edited.hasChanges(original), isFalse);
      });

      test('ignores surrounding description whitespace', () {
        final edited = draft.copyWith(
          instanceDescription: ' Our travel history. ',
        );

        expect(edited.hasChanges(original), isFalse);
      });

      test('ignores equivalent multiline line endings', () {
        final settings = createSettings(instanceDescription: 'First\nSecond');

        final edited = InstanceSettingsDraft.fromSettings(
          settings,
        ).copyWith(instanceDescription: 'First\r\nSecond');

        expect(edited.hasChanges(settings), isFalse);
      });

      test('treats whitespace-only and absent descriptions equally', () {
        final settings = createSettings(instanceDescription: null);

        final edited = InstanceSettingsDraft.fromSettings(
          settings,
        ).copyWith(instanceDescription: ' \t\n ');

        expect(edited.hasChanges(settings), isFalse);
      });

      test('detects invalid changed values', () {
        final edited = draft.copyWith(instanceName: '');

        expect(edited.hasChanges(original), isTrue);
        expect(edited.isValid, isFalse);
      });

      test('restoring original values removes changes', () {
        final edited = draft
            .copyWith(instanceName: 'Travel Together')
            .copyWith(instanceName: original.instanceName);

        expect(edited.hasChanges(original), isFalse);
      });
    });

    group('registration confirmation', () {
      test('requires confirmation when enabling registration', () {
        final edited = draft.copyWith(allowPublicRegistration: true);

        expect(edited.enablesPublicRegistration(original), isTrue);
      });

      test('does not require confirmation when remaining disabled', () {
        expect(draft.enablesPublicRegistration(original), isFalse);
      });

      test('does not require confirmation when remaining enabled', () {
        final settings = createSettings(allowPublicRegistration: true);

        final edited = InstanceSettingsDraft.fromSettings(settings);

        expect(edited.enablesPublicRegistration(settings), isFalse);
      });

      test('does not require confirmation when disabling registration', () {
        final settings = createSettings(allowPublicRegistration: true);

        final edited = InstanceSettingsDraft.fromSettings(
          settings,
        ).copyWith(allowPublicRegistration: false);

        expect(edited.enablesPublicRegistration(settings), isFalse);
      });
    });

    group('update request', () {
      test('produces an empty request for unchanged settings', () {
        final request = draft.toUpdateRequest(original);

        expect(request.isEmpty, isTrue);
        expect(request.toJson(), isEmpty);
      });

      test('sends only the normalized changed name', () {
        final edited = draft.copyWith(instanceName: ' Travel Together ');

        expect(edited.toUpdateRequest(original).toJson(), {
          'instance_name': 'Travel Together',
        });
      });

      test('sends only the normalized changed description', () {
        final edited = draft.copyWith(instanceDescription: ' First\r\nSecond ');

        expect(edited.toUpdateRequest(original).toJson(), {
          'instance_description': 'First\nSecond',
        });
      });

      test('explicitly clears an existing description', () {
        final edited = draft.copyWith(instanceDescription: ' \t ');

        expect(edited.toUpdateRequest(original).toJson(), {
          'instance_description': null,
        });
      });

      test('adds a description when none exists', () {
        final settings = createSettings(instanceDescription: null);

        final edited = InstanceSettingsDraft.fromSettings(
          settings,
        ).copyWith(instanceDescription: 'Our adventures.');

        expect(edited.toUpdateRequest(settings).toJson(), {
          'instance_description': 'Our adventures.',
        });
      });

      test('sends explicit true when enabling registration', () {
        final edited = draft.copyWith(allowPublicRegistration: true);

        expect(edited.toUpdateRequest(original).toJson(), {
          'allow_public_registration': true,
        });
      });

      test('sends explicit false when disabling registration', () {
        final settings = createSettings(allowPublicRegistration: true);

        final edited = InstanceSettingsDraft.fromSettings(
          settings,
        ).copyWith(allowPublicRegistration: false);

        expect(edited.toUpdateRequest(settings).toJson(), {
          'allow_public_registration': false,
        });
      });

      test('includes all changed fields', () {
        final edited = draft.copyWith(
          instanceName: 'Travel Together',
          instanceDescription: '',
          allowPublicRegistration: true,
        );

        expect(edited.toUpdateRequest(original).toJson(), {
          'instance_name': 'Travel Together',
          'instance_description': null,
          'allow_public_registration': true,
        });
      });

      test('omits normalization-only changes', () {
        final edited = draft.copyWith(
          instanceName: ' BeenAround ',
          instanceDescription: ' Our travel history. ',
        );

        expect(edited.toUpdateRequest(original).isEmpty, isTrue);
      });

      test('rejects an invalid name before building a request', () {
        final edited = draft.copyWith(instanceName: '');

        expect(() => edited.toUpdateRequest(original), throwsStateError);
      });

      test('rejects an invalid description before building a request', () {
        final edited = draft.copyWith(instanceDescription: 'a' * 501);

        expect(() => edited.toUpdateRequest(original), throwsStateError);
      });
    });

    group('copyWith', () {
      test('preserves all omitted values', () {
        final copied = draft.copyWith();

        expect(copied.instanceName, draft.instanceName);
        expect(copied.instanceDescription, draft.instanceDescription);
        expect(copied.allowPublicRegistration, draft.allowPublicRegistration);
      });

      test('does not mutate the original draft', () {
        final edited = draft.copyWith(
          instanceName: 'Travel Together',
          instanceDescription: '',
          allowPublicRegistration: true,
        );

        expect(edited.instanceName, 'Travel Together');
        expect(edited.instanceDescription, isEmpty);
        expect(edited.allowPublicRegistration, isTrue);

        expect(draft.instanceName, 'BeenAround');
        expect(draft.instanceDescription, 'Our travel history.');
        expect(draft.allowPublicRegistration, isFalse);
      });

      test('supports explicitly disabling registration', () {
        final enabled = draft.copyWith(allowPublicRegistration: true);

        final disabled = enabled.copyWith(allowPublicRegistration: false);

        expect(disabled.allowPublicRegistration, isFalse);
        expect(enabled.allowPublicRegistration, isTrue);
      });
    });
  });
}
