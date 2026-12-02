import 'package:beenaround/core/presentation/widgets/adaptive_settings_dropdown.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/preferences/presentation/pages/country_count_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/features/preferences/application/continent_assignments_cubit.dart';
import 'package:beenaround/features/preferences/application/continent_assignments_state.dart';
import 'package:beenaround/features/preferences/domain/continent_assignment.dart';

class TestPreferencesCubit extends Cubit<PreferencesState>
    implements PreferencesCubit {
  TestPreferencesCubit({UserPreferences preferences = UserPreferences.defaults})
    : super(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: preferences,
        ),
      );

  @override
  Future<void> loadPreferences({bool force = false}) async {}

  @override
  Future<void> updateAppearance(AppearancePreference appearance) async {}

  @override
  Future<void> updateDistanceUnit(DistanceUnit distanceUnit) async {}

  @override
  Future<void> updateLanguage(LanguagePreference language) async {}

  @override
  Future<void> updateCountryCountingSystem(
    CountryCountingSystem countryCountingSystem,
  ) async {
    final current = state.preferences!;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: current.copyWith(
          countryCountingSystem: countryCountingSystem,
        ),
      ),
    );
  }

  @override
  void clear() {
    emit(const PreferencesState());
  }
}

class TestContinentAssignmentsCubit extends Cubit<ContinentAssignmentsState>
    implements ContinentAssignmentsCubit {
  TestContinentAssignmentsCubit()
    : super(
        const ContinentAssignmentsState(phase: ContinentAssignmentsPhase.ready),
      );

  @override
  Future<void> loadAssignments() async {}

  @override
  Future<void> setAssignment({
    required String countryCode,
    required String continent,
  }) async {}

  @override
  Future<void> resetAssignment({required String countryCode}) async {}

  @override
  void clear() {
    emit(const ContinentAssignmentsState());
  }
}

void main() {
  late TestPreferencesCubit preferencesCubit;
  late TestContinentAssignmentsCubit continentCubit;

  setUp(() {
    preferencesCubit = TestPreferencesCubit();
    continentCubit = TestContinentAssignmentsCubit();
  });

  tearDown(() async {
    await continentCubit.close();
    await preferencesCubit.close();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<PreferencesCubit>.value(value: preferencesCubit),
          BlocProvider<ContinentAssignmentsCubit>.value(value: continentCubit),
        ],
        child: const MaterialApp(home: CountryCountPage()),
      ),
    );
  }

  testWidgets('shows Country Count page sections', (tester) async {
    await pumpPage(tester);

    expect(find.text('Country Count'), findsOneWidget);

    expect(find.text('COUNTRY COUNTING SYSTEM'), findsOneWidget);

    expect(find.text('CONTINENT ASSIGNMENTS'), findsOneWidget);

    // The counting system is now functional, not a placeholder.
    expect(find.text('Country System'), findsOneWidget);

    expect(
      find.byType(AdaptiveSettingsDropdown<CountryCountingSystem>),
      findsOneWidget,
    );
    expect(
      find.text('No configurable continent assignments available.'),
      findsOneWidget,
    );
  });

  testWidgets('shows default country counting system', (tester) async {
    await pumpPage(tester);

    expect(
      preferencesCubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un195,
    );

    expect(find.text('UN (195)'), findsOneWidget);
  });

  testWidgets('shows future integration notice', (tester) async {
    await pumpPage(tester);

    expect(
      find.textContaining('Their effect on travel statistics and maps'),
      findsOneWidget,
    );
  });

  testWidgets('shows back navigation when pushed', (tester) async {
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<PreferencesCubit>.value(value: preferencesCubit),
          BlocProvider<ContinentAssignmentsCubit>.value(value: continentCubit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return Center(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const CountryCountPage(),
                        ),
                      );
                    },
                    child: const Text('Open Country Count'),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Country Count'));
    await tester.pumpAndSettle();

    expect(find.byType(CountryCountPage), findsOneWidget);

    expect(find.byTooltip('Back'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();

    expect(find.text('Open Country Count'), findsOneWidget);

    expect(find.byType(CountryCountPage), findsNothing);
  });
}
