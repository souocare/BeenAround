import 'dart:async';

import 'package:beenaround/core/presentation/widgets/adaptive_settings_dropdown.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/preferences_failure.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/preferences/presentation/widgets/country_counting_system_section.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

class TestPreferencesCubit extends Cubit<PreferencesState>
    implements PreferencesCubit {
  TestPreferencesCubit({
    PreferencesState initialState = const PreferencesState(
      phase: PreferencesPhase.ready,
      preferences: UserPreferences.defaults,
    ),
  }) : super(initialState);

  int loadCalls = 0;
  int updateCalls = 0;

  CountryCountingSystem? requestedSystem;
  Completer<bool>? pendingSave;

  void setState(PreferencesState value) {
    emit(value);
  }

  @override
  Future<void> loadPreferences({bool force = false}) async {
    loadCalls++;

    emit(const PreferencesState(phase: PreferencesPhase.loading));
  }

  @override
  Future<void> updateCountryCountingSystem(
    CountryCountingSystem countryCountingSystem,
  ) async {
    final current = state.preferences;

    if (current == null ||
        state.phase != PreferencesPhase.ready ||
        state.isSaving ||
        current.countryCountingSystem == countryCountingSystem) {
      return;
    }

    updateCalls++;
    requestedSystem = countryCountingSystem;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: current,
        isSaving: true,
      ),
    );

    final pending = pendingSave;

    final success = pending == null ? true : await pending.future;

    if (isClosed) return;

    if (success) {
      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: current.copyWith(
            countryCountingSystem: countryCountingSystem,
          ),
        ),
      );
    } else {
      emit(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: current,
          actionFailure: PreferencesFailure.unavailable,
        ),
      );
    }
  }

  @override
  Future<void> updateAppearance(AppearancePreference appearance) async {}

  @override
  Future<void> updateDistanceUnit(DistanceUnit distanceUnit) async {}

  @override
  Future<void> updateLanguage(LanguagePreference language) async {}

  @override
  void clear() {
    emit(const PreferencesState());
  }
}

void main() {
  late TestPreferencesCubit cubit;

  setUp(() {
    cubit = TestPreferencesCubit();
  });

  tearDown(() async {
    await cubit.close();
  });

  Future<void> pumpSection(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<PreferencesCubit>.value(
        value: cubit,
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CountryCountingSystemSection(),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> selectOption(
    WidgetTester tester,
    CountryCountingSystem system,
  ) async {
    final dropdown = tester
        .widget<AdaptiveSettingsDropdown<CountryCountingSystem>>(
          find.byType(AdaptiveSettingsDropdown<CountryCountingSystem>),
        );

    dropdown.onChanged?.call(system);

    await tester.pump();
  }

  testWidgets('provides all three counting systems', (tester) async {
    await pumpSection(tester);

    final dropdown = tester
        .widget<AdaptiveSettingsDropdown<CountryCountingSystem>>(
          find.byType(AdaptiveSettingsDropdown<CountryCountingSystem>),
        );

    expect(dropdown.value, CountryCountingSystem.un195);

    expect(dropdown.options.map((option) => option.value).toList(), [
      CountryCountingSystem.un195,
      CountryCountingSystem.un197,
      CountryCountingSystem.allTerritories,
    ]);

    expect(dropdown.options.map((option) => option.label).toList(), [
      'UN (195)',
      'UN + Kosovo + Taiwan',
      'UN + All Territories',
    ]);
  });

  testWidgets('selecting another system requests update', (tester) async {
    await pumpSection(tester);

    await selectOption(tester, CountryCountingSystem.un197);

    expect(cubit.updateCalls, 1);
    expect(cubit.requestedSystem, CountryCountingSystem.un197);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );
  });

  testWidgets('selecting current system does not request update', (
    tester,
  ) async {
    await pumpSection(tester);

    await selectOption(tester, CountryCountingSystem.un195);

    expect(cubit.updateCalls, 0);
  });

  testWidgets('keeps confirmed selection while saving', (tester) async {
    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectOption(tester, CountryCountingSystem.un197);

    expect(cubit.state.isSaving, isTrue);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un195,
    );

    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    cubit.pendingSave!.complete(true);

    await tester.pump();

    expect(cubit.state.isSaving, isFalse);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );
  });

  testWidgets('blocks another selection while saving', (tester) async {
    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectOption(tester, CountryCountingSystem.un197);

    expect(cubit.state.isSaving, isTrue);

    await selectOption(tester, CountryCountingSystem.allTerritories);

    expect(cubit.updateCalls, 1);

    cubit.pendingSave!.complete(true);

    await tester.pump();

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );
  });

  testWidgets('failed save preserves previous preference', (tester) async {
    cubit.pendingSave = Completer<bool>();

    await pumpSection(tester);

    await selectOption(tester, CountryCountingSystem.allTerritories);

    cubit.pendingSave!.complete(false);

    await tester.pump();

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un195,
    );

    expect(
      find.textContaining('Unable to save your country counting preference.'),
      findsOneWidget,
    );
  });

  testWidgets('shows loading indicator when preferences are unavailable', (
    tester,
  ) async {
    cubit.setState(const PreferencesState(phase: PreferencesPhase.loading));

    await pumpSection(tester);

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    expect(find.text('UN (195)'), findsNothing);
  });

  testWidgets('shows retry after loading failure', (tester) async {
    cubit.setState(
      const PreferencesState(
        phase: PreferencesPhase.failure,
        failure: PreferencesFailure.unavailable,
      ),
    );

    await pumpSection(tester);

    expect(
      find.text('Unable to load country counting preferences.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Retry'));

    await tester.pump();

    expect(cubit.loadCalls, 1);

    expect(cubit.state.phase, PreferencesPhase.loading);
  });
}
