import 'package:beenaround/app/theme/theme_cubit.dart';
import 'package:beenaround/app/theme/theme_preference_repository.dart';
import 'package:beenaround/core/presentation/widgets/adaptive_settings_dropdown.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/profile/presentation/pages/profile_page.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_settings_tile.dart';
import 'package:beenaround/features/profile/presentation/widgets/theme_option.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';

class FakeProfilePageStatisticsRepository extends Fake
    implements StatisticsRepository {
  @override
  Future<StatisticsOverview> getOverview() async {
    return const StatisticsOverview(
      exploration: StatisticsExploration(
        world: GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
        continents: [],
      ),
      summary: StatisticsOverviewSummary(
        countries: 3,
        cities: 8,
        continents: 2,
        flights: 5,
        trips: 2,
        distanceKm: 12000,
        flightsWithDistance: 5,
      ),
    );
  }
}

class TestPreferencesCubit extends Cubit<PreferencesState>
    implements PreferencesCubit {
  TestPreferencesCubit({UserPreferences preferences = UserPreferences.defaults})
    : super(
        PreferencesState(
          phase: PreferencesPhase.ready,
          preferences: preferences,
        ),
      );

  int appearanceUpdateCalls = 0;
  int distanceUnitUpdateCalls = 0;

  @override
  Future<void> loadPreferences() async {}

  @override
  Future<void> updateAppearance(AppearancePreference appearance) async {
    appearanceUpdateCalls++;

    final current = state.preferences!;

    // Simulate a successful, server-confirmed update.
    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: current.copyWith(appearance: appearance),
      ),
    );
  }

  @override
  Future<void> updateDistanceUnit(DistanceUnit distanceUnit) async {
    distanceUnitUpdateCalls++;

    final current = state.preferences!;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: current.copyWith(distanceUnit: distanceUnit),
      ),
    );
  }

  @override
  Future<void> updateCountryCountingSystem(
    CountryCountingSystem countryCountingSystem,
  ) async {}

  @override
  Future<void> updateLanguage(LanguagePreference language) async {
    final current = state.preferences!;

    emit(
      PreferencesState(
        phase: PreferencesPhase.ready,
        preferences: current.copyWith(language: language),
      ),
    );
  }

  @override
  void clear() {
    emit(const PreferencesState());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Future<TestPreferencesCubit> pumpProfile(
    WidgetTester tester, {
    required bool isAdmin,
    Future<void> Function()? onLogout,
    UserPreferences preferences = UserPreferences.defaults,
  }) async {
    final themeCubit = ThemeCubit(
      repository: ThemePreferenceRepository(
        preferences: SharedPreferencesAsync(),
      ),
    );

    final preferencesCubit = TestPreferencesCubit(preferences: preferences);

    addTearDown(themeCubit.close);
    addTearDown(preferencesCubit.close);

    await tester.pumpWidget(
      RepositoryProvider<StatisticsRepository>(
        create: (_) => FakeProfilePageStatisticsRepository(),
        child: MultiBlocProvider(
          providers: [
            BlocProvider<ThemeCubit>.value(value: themeCubit),
            BlocProvider<PreferencesCubit>.value(value: preferencesCubit),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ProfilePage(
                user: AuthenticatedUser(
                  id: 'user-id',
                  username: 'goncalo',
                  displayName: 'Gonçalo',
                  isAdmin: isAdmin,
                ),
                onLogout: onLogout ?? () async {},
              ),
            ),
          ),
        ),
      ),
    );

    return preferencesCubit;
  }

  testWidgets('shows all personal settings groups', (tester) async {
    await pumpProfile(tester, isAdmin: false);

    expect(find.text('ACCOUNT'), findsOneWidget);
    expect(find.text('PREFERENCES'), findsOneWidget);
    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('DATA'), findsOneWidget);
    expect(find.text('ABOUT'), findsOneWidget);

    expect(find.text('Personal Information'), findsOneWidget);
    expect(find.text('Country Count'), findsOneWidget);
    expect(find.text('Export My Data'), findsOneWidget);
  });

  testWidgets('shows administration only for administrators', (tester) async {
    await pumpProfile(tester, isAdmin: true);

    expect(find.text('ADMINISTRATION'), findsOneWidget);
    expect(find.text('User Management'), findsOneWidget);
    expect(find.text('Server Overview'), findsOneWidget);
    expect(find.text('Instance Settings'), findsOneWidget);
  });

  testWidgets('hides administration for regular users', (tester) async {
    await pumpProfile(tester, isAdmin: false);

    expect(find.text('ADMINISTRATION'), findsNothing);
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Instance Settings'), findsNothing);
  });

  testWidgets('updates authenticated appearance selection', (tester) async {
    final preferencesCubit = await pumpProfile(tester, isAdmin: false);

    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.dark,
    );

    final lightOption = find.text('Light');

    await Scrollable.ensureVisible(
      tester.element(lightOption),
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
    );

    await tester.pumpAndSettle();

    final rect = tester.getRect(lightOption);

    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(screenHeight));

    await tester.tap(lightOption);
    await tester.pumpAndSettle();

    // The Profile requests an authenticated preference update.
    expect(preferencesCubit.appearanceUpdateCalls, 1);

    // The simulated server-confirmed appearance is now Light.
    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.light,
    );

    // The selected option follows the confirmed preference.
    final lightWidget = tester.widget<ThemeOption>(
      find.widgetWithText(ThemeOption, 'Light'),
    );

    expect(lightWidget.selectedMode, ThemeMode.light);
  });
  testWidgets('preserves logout callback', (tester) async {
    var loggedOut = false;

    await pumpProfile(
      tester,
      isAdmin: false,
      onLogout: () async {
        loggedOut = true;
      },
    );

    await tester.ensureVisible(find.text('Sign Out'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();

    expect(loggedOut, isTrue);
  });
  testWidgets('displays travel statistics from repository', (tester) async {
    await pumpProfile(tester, isAdmin: false);

    await tester.pumpAndSettle();

    expect(find.textContaining('3 Countries'), findsOneWidget);
    expect(find.textContaining('8 Cities'), findsOneWidget);
    expect(find.textContaining('2 Trips'), findsOneWidget);
  });
  testWidgets('updates distance unit preference', (tester) async {
    final preferencesCubit = await pumpProfile(tester, isAdmin: false);

    expect(preferencesCubit.state.preferences?.distanceUnit, DistanceUnit.km);

    final dropdownFinder = find.byKey(const ValueKey('distance-unit-dropdown'));

    // Bring the dropdown into the visible viewport.
    await Scrollable.ensureVisible(
      tester.element(dropdownFinder),
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
    );

    await tester.pumpAndSettle();

    // Ensure the dropdown is visible on screen.
    final rect = tester.getRect(dropdownFinder);

    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(screenHeight));

    // Verify the initial value and available options.
    final dropdown = tester.widget<AdaptiveSettingsDropdown<DistanceUnit>>(
      dropdownFinder,
    );

    expect(dropdown.value, DistanceUnit.km);
    expect(dropdown.onChanged, isNotNull);

    expect(dropdown.options.map((option) => option.value).toList(), [
      DistanceUnit.km,
      DistanceUnit.mi,
    ]);

    // Simulate a selection from the native iOS menu.
    dropdown.onChanged?.call(DistanceUnit.mi);

    // Allow the Cubit notification and BlocBuilder to rebuild.
    await tester.pump();
    await tester.pump();

    // Verify that Profile requested the preference update.
    expect(preferencesCubit.distanceUnitUpdateCalls, 1);

    // Verify the confirmed preference.
    expect(preferencesCubit.state.preferences?.distanceUnit, DistanceUnit.mi);

    // Verify that the UI reflects the confirmed value.
    final updatedDropdown = tester
        .widget<AdaptiveSettingsDropdown<DistanceUnit>>(dropdownFinder);

    expect(updatedDropdown.value, DistanceUnit.mi);
  });
  testWidgets('hides administration for regular users', (tester) async {
    await pumpProfile(tester, isAdmin: false);

    expect(find.text('ADMINISTRATION'), findsNothing);
    expect(find.text('User Management'), findsNothing);
    expect(find.text('Instance Settings'), findsNothing);
  });
  testWidgets('future administration features remain disabled', (tester) async {
    await pumpProfile(tester, isAdmin: true);

    final userManagement = tester.widget<ProfileSettingsTile>(
      find.widgetWithText(ProfileSettingsTile, 'User Management'),
    );

    final instanceSettings = tester.widget<ProfileSettingsTile>(
      find.widgetWithText(ProfileSettingsTile, 'Instance Settings'),
    );

    expect(userManagement.onTap, isNull);
    expect(instanceSettings.onTap, isNull);
  });
  testWidgets('future administration features remain disabled', (tester) async {
    await pumpProfile(tester, isAdmin: true);

    final userManagement = tester.widget<ProfileSettingsTile>(
      find.widgetWithText(ProfileSettingsTile, 'User Management'),
    );

    final instanceSettings = tester.widget<ProfileSettingsTile>(
      find.widgetWithText(ProfileSettingsTile, 'Instance Settings'),
    );

    expect(userManagement.onTap, isNull);
    expect(instanceSettings.onTap, isNull);
  });
  testWidgets('Server Overview is enabled for administrators', (tester) async {
    await pumpProfile(tester, isAdmin: true);

    final serverOverview = tester.widget<ProfileSettingsTile>(
      find.widgetWithText(ProfileSettingsTile, 'Server Overview'),
    );

    expect(serverOverview.onTap, isNotNull);
  });
}
