import 'dart:async';

import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/preferences_failure.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_preferences_section.dart';
import 'package:beenaround/features/profile/presentation/widgets/theme_option.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class TestPreferencesCubit extends Cubit<PreferencesState>
    implements PreferencesCubit {
  TestPreferencesCubit({
    PreferencesState initialState = const PreferencesState(),
  }) : super(initialState);

  int loadCalls = 0;
  int appearanceCalls = 0;
  int distanceUnitCalls = 0;

  AppearancePreference? requestedAppearance;
  DistanceUnit? requestedDistanceUnit;

  Completer<bool>? pendingSave;

  void setState(PreferencesState value) {
    emit(value);
  }

  @override
  Future<void> loadPreferences() async {
    loadCalls++;

    emit(const PreferencesState(phase: PreferencesPhase.loading));
  }

  @override
  Future<void> updateAppearance(AppearancePreference appearance) async {
    appearanceCalls++;
    requestedAppearance = appearance;

    await _save(appearance: appearance);
  }

  @override
  Future<void> updateDistanceUnit(DistanceUnit distanceUnit) async {
    distanceUnitCalls++;
    requestedDistanceUnit = distanceUnit;

    await _save(distanceUnit: distanceUnit);
  }

  @override
  Future<void> updateCountryCountingSystem(
    CountryCountingSystem countryCountingSystem,
  ) async {}

  Future<void> _save({
    AppearancePreference? appearance,
    DistanceUnit? distanceUnit,
  }) async {
    final confirmed = state.preferences!;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: confirmed,
        isSaving: true,
      ),
    );

    final pending = pendingSave;

    if (pending == null) {
      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: confirmed.copyWith(
            appearance: appearance,
            distanceUnit: distanceUnit,
          ),
        ),
      );

      return;
    }

    final success = await pending.future;

    if (isClosed) return;

    if (success) {
      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: confirmed.copyWith(
            appearance: appearance,
            distanceUnit: distanceUnit,
          ),
        ),
      );
    } else {
      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: confirmed,
          actionFailure: PreferencesFailure.unavailable,
        ),
      );
    }
  }

  @override
  Future<void> updateLanguage(LanguagePreference language) async {}

  @override
  void clear() {
    emit(const PreferencesState());
  }
}

void main() {
  late TestPreferencesCubit preferencesCubit;

  setUp(() {
    preferencesCubit = TestPreferencesCubit();
  });

  tearDown(() async {
    await preferencesCubit.close();
  });

  Future<void> pumpSection(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<PreferencesCubit>.value(
        value: preferencesCubit,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: ProfilePreferencesSection(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> makeVisible(WidgetTester tester, Finder finder) async {
    await Scrollable.ensureVisible(
      tester.element(finder),
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
    );

    await tester.pumpAndSettle();
  }

  void setReady({
    AppearancePreference appearance = AppearancePreference.dark,
    DistanceUnit distanceUnit = DistanceUnit.km,
  }) {
    preferencesCubit.setState(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: UserPreferences.defaults.copyWith(
          appearance: appearance,
          distanceUnit: distanceUnit,
        ),
      ),
    );
  }

  testWidgets('shows loading indicator while preferences load', (tester) async {
    preferencesCubit.setState(
      const PreferencesState(phase: PreferencesPhase.loading),
    );

    await pumpSection(tester);

    expect(find.text('Loading preferences...'), findsOneWidget);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    expect(find.byType(ThemeOption), findsNothing);
  });

  testWidgets('shows Retry when loading fails', (tester) async {
    preferencesCubit.setState(
      const PreferencesState(
        phase: PreferencesPhase.failure,
        failure: PreferencesFailure.unavailable,
      ),
    );

    await pumpSection(tester);

    expect(find.text('Unable to load preferences.'), findsOneWidget);

    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();

    expect(preferencesCubit.loadCalls, 1);

    expect(preferencesCubit.state.phase, PreferencesPhase.loading);
  });

  testWidgets('displays server-confirmed preferences', (tester) async {
    setReady(
      appearance: AppearancePreference.light,
      distanceUnit: DistanceUnit.mi,
    );

    await pumpSection(tester);

    expect(find.text('English'), findsOneWidget);

    final segmented = tester.widget<SegmentedButton<DistanceUnit>>(
      find.byType(SegmentedButton<DistanceUnit>),
    );

    expect(segmented.selected, {DistanceUnit.mi});

    final lightOption = tester.widget<ThemeOption>(
      find.widgetWithText(ThemeOption, 'Light'),
    );

    expect(lightOption.selectedMode, ThemeMode.light);

    final darkOption = tester.widget<ThemeOption>(
      find.widgetWithText(ThemeOption, 'Dark'),
    );

    expect(darkOption.selectedMode, ThemeMode.light);
  });

  testWidgets('appearance remains unchanged while saving', (tester) async {
    setReady();

    preferencesCubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    final lightFinder = find.widgetWithText(ThemeOption, 'Light');

    await makeVisible(tester, lightFinder);

    await tester.tap(lightFinder);
    await tester.pump();

    expect(preferencesCubit.appearanceCalls, 1);
    expect(preferencesCubit.requestedAppearance, AppearancePreference.light);

    expect(preferencesCubit.state.isSaving, isTrue);

    // The confirmed preference remains Dark during the request.
    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.dark,
    );

    final lightOption = tester.widget<ThemeOption>(lightFinder);

    expect(lightOption.selectedMode, ThemeMode.dark);
    expect(lightOption.onTap, isNull);

    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    preferencesCubit.pendingSave!.complete(true);

    await tester.pump();

    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.light,
    );

    expect(preferencesCubit.state.isSaving, isFalse);
  });

  testWidgets('successful appearance update changes selection', (tester) async {
    setReady();

    await pumpSection(tester);

    final lightFinder = find.widgetWithText(ThemeOption, 'Light');

    await makeVisible(tester, lightFinder);

    await tester.tap(lightFinder);
    await tester.pump();

    expect(preferencesCubit.appearanceCalls, 1);

    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.light,
    );

    final lightOption = tester.widget<ThemeOption>(lightFinder);

    expect(lightOption.selectedMode, ThemeMode.light);
  });

  testWidgets('failed appearance update preserves previous selection', (
    tester,
  ) async {
    setReady();

    preferencesCubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    final lightFinder = find.widgetWithText(ThemeOption, 'Light');

    await makeVisible(tester, lightFinder);

    await tester.tap(lightFinder);
    await tester.pump();

    preferencesCubit.pendingSave!.complete(false);

    await tester.pump();

    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.dark,
    );

    expect(
      preferencesCubit.state.actionFailure,
      PreferencesFailure.unavailable,
    );

    expect(
      find.text('Unable to save your preferences. Please try again.'),
      findsOneWidget,
    );

    final lightOption = tester.widget<ThemeOption>(lightFinder);

    expect(lightOption.selectedMode, ThemeMode.dark);
    expect(lightOption.onTap, isNotNull);
  });

  testWidgets('distance unit update uses authenticated preferences', (
    tester,
  ) async {
    setReady();

    await pumpSection(tester);

    final milesFinder = find.text('Miles');

    await makeVisible(tester, milesFinder);

    await tester.tap(milesFinder);
    await tester.pump();

    expect(preferencesCubit.distanceUnitCalls, 1);

    expect(preferencesCubit.requestedDistanceUnit, DistanceUnit.mi);

    expect(preferencesCubit.state.preferences?.distanceUnit, DistanceUnit.mi);

    final segmented = tester.widget<SegmentedButton<DistanceUnit>>(
      find.byType(SegmentedButton<DistanceUnit>),
    );

    expect(segmented.selected, {DistanceUnit.mi});
  });

  testWidgets('distance unit controls are disabled while saving', (
    tester,
  ) async {
    setReady();

    preferencesCubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    final milesFinder = find.text('Miles');

    await makeVisible(tester, milesFinder);

    await tester.tap(milesFinder);
    await tester.pump();

    final segmented = tester.widget<SegmentedButton<DistanceUnit>>(
      find.byType(SegmentedButton<DistanceUnit>),
    );

    expect(segmented.selected, {DistanceUnit.km});
    expect(segmented.onSelectionChanged, isNull);

    preferencesCubit.pendingSave!.complete(true);

    await tester.pump();

    final updated = tester.widget<SegmentedButton<DistanceUnit>>(
      find.byType(SegmentedButton<DistanceUnit>),
    );

    expect(updated.selected, {DistanceUnit.mi});
  });

  testWidgets('language is displayed without unsupported choices', (
    tester,
  ) async {
    setReady();

    await pumpSection(tester);

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);

    expect(find.byType(DropdownButton<LanguagePreference>), findsNothing);
  });
}
