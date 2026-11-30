import 'package:beenaround/features/administration/application/instance_settings_state.dart';
import 'package:beenaround/features/administration/domain/administration_failure.dart';
import 'package:beenaround/features/administration/domain/instance_settings.dart';
import 'package:beenaround/features/administration/domain/instance_settings_draft.dart';
import 'package:beenaround/features/administration/domain/instance_settings_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InstanceSettings settings;
  late InstanceSettingsDraft draft;

  setUp(() {
    settings = InstanceSettings(
      instanceName: 'BeenAround',
      instanceDescription: 'Our travel history.',
      allowPublicRegistration: false,
      createdAt: DateTime.utc(2026, 11, 28),
      updatedAt: DateTime.utc(2026, 11, 29),
    );

    draft = InstanceSettingsDraft.fromSettings(settings);
  });

  InstanceSettingsState createState({
    InstanceSettingsPhase phase = InstanceSettingsPhase.ready,
    InstanceSettingsDraft? edited,
    AdministrationFailure? administrationFailure,
    InstanceSettingsFailure? settingsFailure,
  }) {
    return InstanceSettingsState(
      phase: phase,
      settings: settings,
      draft: edited ?? draft,
      administrationFailure: administrationFailure,
      settingsFailure: settingsFailure,
    );
  }

  group('InstanceSettingsState', () {
    test('initial state has no administrative data', () {
      const state = InstanceSettingsState();

      expect(state.phase, InstanceSettingsPhase.initial);
      expect(state.settings, isNull);
      expect(state.draft, isNull);
      expect(state.administrationFailure, isNull);
      expect(state.settingsFailure, isNull);

      expect(state.isLoading, isFalse);
      expect(state.isSaving, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.isReady, isFalse);
      expect(state.hasLoadFailure, isFalse);
      expect(state.hasSaveFailure, isFalse);
      expect(state.isAccessDenied, isFalse);
      expect(state.hasSettings, isFalse);
      expect(state.hasChanges, isFalse);
      expect(state.isValid, isFalse);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
      expect(state.requiresRegistrationConfirmation, isFalse);
    });

    test('loading state is busy and cannot be edited', () {
      const state = InstanceSettingsState(phase: InstanceSettingsPhase.loading);

      expect(state.isLoading, isTrue);
      expect(state.isBusy, isTrue);
      expect(state.isSaving, isFalse);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
    });

    test('ready unchanged settings are editable but cannot be saved', () {
      final state = createState();

      expect(state.isReady, isTrue);
      expect(state.hasSettings, isTrue);
      expect(state.settings, same(settings));
      expect(state.draft, same(draft));
      expect(state.isValid, isTrue);
      expect(state.hasChanges, isFalse);
      expect(state.canEdit, isTrue);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
    });

    test('valid changed settings can be saved or discarded', () {
      final state = createState(
        edited: draft.copyWith(instanceName: 'Travel Together'),
      );

      expect(state.hasChanges, isTrue);
      expect(state.isValid, isTrue);
      expect(state.canEdit, isTrue);
      expect(state.canSave, isTrue);
      expect(state.canDiscard, isTrue);
    });

    test('invalid changed settings can be discarded but not saved', () {
      final state = createState(edited: draft.copyWith(instanceName: ''));

      expect(state.hasChanges, isTrue);
      expect(state.isValid, isFalse);
      expect(state.canEdit, isTrue);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isTrue);
    });

    test('normalization-only changes do not enable saving', () {
      final state = createState(
        edited: draft.copyWith(instanceName: ' BeenAround '),
      );

      expect(state.isValid, isTrue);
      expect(state.hasChanges, isFalse);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
    });

    test('saving retains data but blocks form operations', () {
      final edited = draft.copyWith(instanceName: 'Travel Together');

      final state = createState(
        phase: InstanceSettingsPhase.saving,
        edited: edited,
      );

      expect(state.isSaving, isTrue);
      expect(state.isBusy, isTrue);
      expect(state.isReady, isFalse);
      expect(state.hasSettings, isTrue);
      expect(state.settings, same(settings));
      expect(state.draft, same(edited));
      expect(state.hasChanges, isTrue);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
    });

    test('load failure does not allow form operations', () {
      const state = InstanceSettingsState(
        phase: InstanceSettingsPhase.loadFailure,
        administrationFailure: AdministrationFailure.unavailable,
      );

      expect(state.hasLoadFailure, isTrue);
      expect(state.hasSaveFailure, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.hasSettings, isFalse);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.canDiscard, isFalse);
      expect(state.administrationFailure, AdministrationFailure.unavailable);
    });

    test('recoverable save failure retains editable changes', () {
      final edited = draft.copyWith(instanceName: 'Travel Together');

      final state = createState(
        phase: InstanceSettingsPhase.saveFailure,
        edited: edited,
        administrationFailure: AdministrationFailure.unavailable,
      );

      expect(state.hasSaveFailure, isTrue);
      expect(state.hasLoadFailure, isFalse);
      expect(state.isBusy, isFalse);
      expect(state.settings, same(settings));
      expect(state.draft, same(edited));
      expect(state.canEdit, isTrue);
      expect(state.canSave, isTrue);
      expect(state.canDiscard, isTrue);
    });

    test('retains backend validation failure separately', () {
      final state = createState(
        phase: InstanceSettingsPhase.saveFailure,
        edited: draft.copyWith(instanceName: 'Travel Together'),
        settingsFailure: InstanceSettingsFailure.validation,
      );

      expect(state.hasSaveFailure, isTrue);
      expect(state.settingsFailure, InstanceSettingsFailure.validation);
      expect(state.administrationFailure, isNull);
      expect(state.canEdit, isTrue);
      expect(state.canSave, isTrue);
    });

    for (final phase in [
      InstanceSettingsPhase.unauthorized,
      InstanceSettingsPhase.forbidden,
    ]) {
      test('$phase does not expose editable data', () {
        final state = InstanceSettingsState(phase: phase);

        expect(state.isAccessDenied, isTrue);
        expect(state.settings, isNull);
        expect(state.draft, isNull);
        expect(state.hasSettings, isFalse);
        expect(state.canEdit, isFalse);
        expect(state.canSave, isFalse);
        expect(state.canDiscard, isFalse);
      });
    }

    test('requires confirmation when enabling registration', () {
      final state = createState(
        edited: draft.copyWith(allowPublicRegistration: true),
      );

      expect(state.requiresRegistrationConfirmation, isTrue);
      expect(state.canSave, isTrue);
    });

    test('does not require confirmation for unrelated changes', () {
      final state = createState(
        edited: draft.copyWith(instanceName: 'Travel Together'),
      );

      expect(state.requiresRegistrationConfirmation, isFalse);
    });

    test('missing draft prevents editing and saving', () {
      final state = InstanceSettingsState(
        phase: InstanceSettingsPhase.ready,
        settings: settings,
      );

      expect(state.hasSettings, isFalse);
      expect(state.hasChanges, isFalse);
      expect(state.isValid, isFalse);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.requiresRegistrationConfirmation, isFalse);
    });

    test('missing confirmed snapshot prevents editing and saving', () {
      final state = InstanceSettingsState(
        phase: InstanceSettingsPhase.ready,
        draft: draft,
      );

      expect(state.hasSettings, isFalse);
      expect(state.hasChanges, isFalse);
      expect(state.canEdit, isFalse);
      expect(state.canSave, isFalse);
      expect(state.requiresRegistrationConfirmation, isFalse);
    });
  });
}
