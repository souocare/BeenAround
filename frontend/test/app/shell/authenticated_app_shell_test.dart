import 'package:beenaround/app/shell/authenticated_app_shell.dart';
import 'package:beenaround/app/theme/app_theme.dart';
import 'package:beenaround/core/widgets/beenaround_wordmark.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/preferences/presentation/appearance_theme_mapper.dart';
import 'package:beenaround/features/statistics/domain/aviation_overview.dart';
import 'package:beenaround/features/statistics/domain/geography_milestones.dart';
import 'package:beenaround/features/statistics/domain/geography_personal_details.dart';
import 'package:beenaround/features/statistics/domain/statistics_highlights.dart';
import 'package:beenaround/features/statistics/domain/statistics_timeline.dart';
import 'package:beenaround/features/trips/domain/trip_association_repository.dart';
import 'package:beenaround/features/trips/domain/trip_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/app/theme/theme_cubit.dart';
import 'package:beenaround/app/theme/theme_preference_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:beenaround/features/explore/application/explore_cubit.dart';
import 'package:beenaround/features/explore/data/countries_repository.dart';
import 'package:beenaround/features/explore/domain/country.dart';
import 'package:beenaround/features/explore/domain/country_visit.dart';
import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:beenaround/core/models/visit_date_precision.dart';
import 'package:beenaround/features/geography/domain/city.dart';
import 'package:beenaround/features/geography/domain/city_visit.dart';
import 'package:beenaround/features/geography/domain/city_repository.dart';
import 'package:beenaround/features/geography/domain/city_visits_repository.dart';
import 'package:beenaround/features/geography/domain/city_search_result.dart';
import 'package:beenaround/features/geography/domain/city_sort.dart';
import 'package:beenaround/features/geography/domain/country_city_count.dart';
import 'package:beenaround/features/geography/domain/country_visit_date_expansion.dart';
import 'package:beenaround/features/geography/domain/new_country_visit_input.dart';

import 'package:beenaround/features/residences/domain/residence.dart';
import 'package:beenaround/features/residences/domain/residence_repository.dart';
import 'package:beenaround/features/residences/domain/residence_input.dart';
import 'package:beenaround/features/residences/domain/residence_changes.dart';
import 'package:beenaround/features/residences/domain/residence_overlap.dart';

import 'package:beenaround/features/wishlist/domain/wishlist_entry.dart';
import 'package:beenaround/features/wishlist/domain/wishlist_repository.dart';
import 'package:beenaround/features/wishlist/domain/wishlist_entry_input.dart';
import 'package:beenaround/features/wishlist/domain/wishlist_creation_result.dart';

import 'package:beenaround/features/trips/domain/trip.dart';
import 'package:beenaround/features/trips/domain/trip_repository.dart';

import '../../features/trips/application/trip_associations_cubit_test.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/geography_rankings.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';

import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/preferences_repository.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';

class FakeCountriesRepository implements CountriesRepository {
  @override
  Future<List<Country>> getCountries() async => const [];

  @override
  Future<List<CountryVisit>> getCountryVisits() async => const [];

  @override
  Future<CountryVisit> createCountryVisit({
    required String countryCode,
    DateTime? startedOn,
    DateTime? endedOn,
    VisitDatePrecision? startedOnPrecision,
    VisitDatePrecision? endedOnPrecision,
  }) {
    throw UnimplementedError(
      'Country visit creation is not used by this test.',
    );
  }

  @override
  Future<CountryVisit> updateCountryVisit({
    required String visitId,
    required Map<String, dynamic> changes,
  }) {
    throw UnimplementedError(
      'Country visit updates are not used by this test.',
    );
  }

  @override
  Future<void> deleteCountryVisit({required String visitId}) {
    throw UnimplementedError(
      'Country visit deletion is not used by this test.',
    );
  }
}

class FakeCityVisitsRepository implements CityVisitsRepository {
  @override
  Future<List<CityVisit>> getCityVisits() async => const [];

  @override
  Future<CityVisit> createCityVisit({
    required int cityId,
    required DateTime startedOn,
    required DateTime endedOn,
    VisitDatePrecision startedOnPrecision = VisitDatePrecision.day,
    VisitDatePrecision endedOnPrecision = VisitDatePrecision.day,
    String? countryVisitId,
    NewCountryVisitInput? newCountryVisit,
    CountryVisitDateExpansion? countryDateExpansion,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<CityVisit> updateCityVisit({
    required String visitId,
    required Map<String, dynamic> changes,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteCityVisit({required String visitId}) {
    throw UnimplementedError();
  }
}

class FakeCityRepository implements CityRepository {
  @override
  Future<List<City>> resolveByIds({required List<int> cityIds}) async {
    return const [];
  }

  @override
  Future<CitySearchResult> search({
    String? query,
    String? countryCode,
    CitySort sort = CitySort.population,
    int limit = 20,
    int offset = 0,
  }) async {
    return CitySearchResult(
      items: const [],
      total: 0,
      limit: limit,
      offset: offset,
    );
  }

  @override
  Future<List<CountryCityCount>> listCountryCityCounts() async {
    return const [];
  }
}

class FakeResidenceRepository implements ResidenceRepository {
  @override
  Future<List<Residence>> getResidences() async => const [];

  @override
  Future<Residence> getResidence({required String residenceId}) {
    throw UnimplementedError();
  }

  @override
  Future<Residence> createResidence({
    required ResidenceInput input,
    ResidenceOverlapProposal? overlapConfirmation,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<Residence> updateResidence({
    required String residenceId,
    required ResidenceChanges changes,
    ResidenceOverlapProposal? overlapConfirmation,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteResidence({required String residenceId}) {
    throw UnimplementedError();
  }
}

class FakeWishlistRepository implements WishlistRepository {
  @override
  Future<List<WishlistEntry>> getWishlistEntries() async => const [];

  @override
  Future<WishlistEntry> getWishlistEntry({required String entryId}) {
    throw UnimplementedError();
  }

  @override
  Future<WishlistCreationResult> addWishlistEntry({
    required WishlistEntryInput input,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<WishlistEntry> updateWishlistNote({
    required String entryId,
    required String? note,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteWishlistEntry({required String entryId}) {
    throw UnimplementedError();
  }
}

class FakeTripRepository implements TripRepository {
  @override
  Future<List<Trip>> getTrips() async => const [];

  @override
  Future<List<Trip>> getTripsForCountry({required String countryCode}) {
    throw UnimplementedError('Country Trips are not exercised by this test.');
  }

  @override
  Future<List<Trip>> getTripsForCity({required int cityId}) {
    throw UnimplementedError('City Trips are not exercised by this test.');
  }

  @override
  Future<Trip> getTrip({required String tripId}) {
    throw UnimplementedError('Trip details are not used by these tests.');
  }

  @override
  Future<Trip> createTrip({required TripInput input}) {
    throw UnimplementedError();
  }

  @override
  Future<Trip> updateTrip({required String tripId, required TripInput input}) {
    throw UnimplementedError();
  }

  @override
  Future<void> deleteTrip({required String tripId}) {
    throw UnimplementedError();
  }
}

class FakeStatisticsRepository extends Fake implements StatisticsRepository {
  @override
  Future<StatisticsOverview> getOverview() async {
    return const StatisticsOverview(
      exploration: StatisticsExploration(
        world: GeographicCoverage(explored: 3, total: 249, percentage: 1.2),
        continents: [
          ContinentCoverage(
            name: 'Europe',
            explored: 2,
            total: 51,
            percentage: 3.92,
          ),
          ContinentCoverage(
            name: 'Asia',
            explored: 1,
            total: 53,
            percentage: 1.89,
          ),
        ],
      ),
      summary: StatisticsOverviewSummary(
        countries: 3,
        cities: 8,
        continents: 2,
        flights: 12,
        trips: 4,
        distanceKm: 25680,
        flightsWithDistance: 12,
      ),
    );
  }

  @override
  Future<StatisticsTimeline> getTimeline() async {
    return const StatisticsTimeline(years: []);
  }

  @override
  Future<StatisticsHighlights> getHighlights() async {
    return const StatisticsHighlights(
      geography: GeographyHighlights(
        mostVisitedCountry: null,
        mostVisitedCity: null,
        countriesLivedIn: 0,
      ),
      aviation: AviationHighlights(
        mostUsedAirport: null,
        mostFlownAirline: null,
        longestFlight: null,
      ),
      trips: TripsHighlights(
        mostDestinationsTrip: null,
        mostFlightsTrip: null,
        longestTrip: null,
      ),
    );
  }

  @override
  Future<GeographyRankings> getGeographyRankings() async {
    return const GeographyRankings(countries: [], cities: []);
  }

  @override
  Future<GeographyMilestones> getGeographyMilestones() async {
    return GeographyMilestones.fromJson({
      'first_country': {'status': 'unavailable'},
      'latest_new_country': {'status': 'unavailable'},
      'first_city': {'status': 'unavailable'},
      'latest_new_city': {'status': 'unavailable'},
    });
  }

  @override
  Future<GeographyPersonalDetails> getGeographyPersonalDetails() async {
    return GeographyPersonalDetails.fromJson({
      'residences': {
        'country_count': 0,
        'city_count': 0,
        'residence_count': 0,
        'countries': [],
      },
      'wishlist': {
        'country_count': 0,
        'city_count': 0,
        'countries': [],
        'cities': [],
      },
    });
  }

  @override
  Future<AviationOverview> getAviationOverview() async {
    return AviationOverview.fromJson({
      'airports_used': 0,
      'airlines_flown': 0,
      'routes_flown': 0,
      'flight_time_minutes': 0,
      'flights_with_duration': 0,
    });
  }
}

class FakeShellSessionRepository implements SessionRepository {
  FakeShellSessionRepository(this.user);

  final AuthenticatedUser user;

  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return user;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError(
      'Mobile token refresh is not used by AppShell tests.',
    );
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

class FakeShellPreferencesRepository implements PreferencesRepository {
  UserPreferences preferences = UserPreferences.defaults;

  @override
  Future<UserPreferences> getPreferences() async {
    return preferences;
  }

  @override
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) async {
    preferences = preferences.copyWith(
      appearance: appearance,
      language: language,
      distanceUnit: distanceUnit,
      countryCountingSystem: countryCountingSystem,
    );

    return preferences;
  }
}

void main() {
  late ThemeCubit themeCubit;
  late FakeShellPreferencesRepository preferencesRepository;
  const user = AuthenticatedUser(
    id: 'user-1',
    username: 'goncalo',
    displayName: 'Gonçalo',
    isAdmin: true,
  );

  Future<void> pumpShell(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Future<void> Function()? onLogout,
    UserPreferences? initialPreferences,
  }) async {
    final themeOwner = Object();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;

    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final exploreCubit = ExploreCubit(repository: FakeCountriesRepository());

    await exploreCubit.load();

    addTearDown(exploreCubit.close);
    final authCubit = AuthCubit(
      sessionRepository: FakeShellSessionRepository(user),
      tokenStorage: null,
      isWeb: true,
    );

    addTearDown(authCubit.close);

    await authCubit.acceptLogin(const LoginResult(user: user));

    preferencesRepository = FakeShellPreferencesRepository();
    if (initialPreferences != null) {
      preferencesRepository.preferences = initialPreferences;
    }

    final preferencesCubit = PreferencesCubit(
      repository: preferencesRepository,
      authCubit: authCubit,
    );

    addTearDown(preferencesCubit.close);

    themeCubit = ThemeCubit(
      repository: ThemePreferenceRepository(
        preferences: SharedPreferencesAsync(),
      ),
    );

    addTearDown(themeCubit.close);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<CityVisitsRepository>(
            create: (_) => FakeCityVisitsRepository(),
          ),
          RepositoryProvider<CityRepository>(
            create: (_) => FakeCityRepository(),
          ),
          RepositoryProvider<ResidenceRepository>(
            create: (_) => FakeResidenceRepository(),
          ),
          RepositoryProvider<WishlistRepository>(
            create: (_) => FakeWishlistRepository(),
          ),
          RepositoryProvider<TripRepository>(
            create: (_) => FakeTripRepository(),
          ),
          RepositoryProvider<StatisticsRepository>(
            create: (_) => FakeStatisticsRepository(),
          ),
          RepositoryProvider<TripAssociationRepository>(
            create: (_) => FakeTripAssociationRepository(),
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<ThemeCubit>.value(value: themeCubit),
            BlocProvider<ExploreCubit>.value(value: exploreCubit),
            BlocProvider<AuthCubit>.value(value: authCubit),
            BlocProvider<PreferencesCubit>.value(value: preferencesCubit),
          ],
          child: BlocListener<PreferencesCubit, PreferencesState>(
            listenWhen: (previous, current) {
              return current.preferences != null &&
                  current.preferences!.appearance !=
                      previous.preferences?.appearance;
            },
            listener: (context, state) {
              final preferences = state.preferences;

              if (preferences == null) return;

              context.read<ThemeCubit>().applyAuthenticatedTheme(
                owner: themeOwner,
                mode: preferences.appearance.toThemeMode(),
              );
            },
            child: BlocBuilder<ThemeCubit, ThemeMode>(
              builder: (context, mode) {
                return MaterialApp(
                  theme: AppTheme.light,
                  darkTheme: AppTheme.dark,
                  themeMode: mode,
                  home: AuthenticatedAppShell(
                    user: user,
                    onLogout: onLogout ?? () async {},
                    mapPageBuilder: (_) =>
                        const SizedBox(key: Key('testMapPage')),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await preferencesCubit.loadPreferences();

    await tester.pumpAndSettle();
  }

  Future<void> openProfile(WidgetTester tester) async {
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Profile'),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('APPEARANCE'), findsOneWidget);
  }

  Future<void> bringProfileControlIntoView(
    WidgetTester tester,
    Finder target,
  ) async {
    final scrollView = find.byType(SingleChildScrollView);

    expect(scrollView, findsOneWidget);
    expect(target, findsOneWidget);

    const maxAttempts = 12;
    const margin = 12.0;

    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      final viewport = tester.getRect(scrollView);
      final targetRect = tester.getRect(target);

      final isVisible =
          targetRect.top >= viewport.top + margin &&
          targetRect.bottom <= viewport.bottom - margin;

      if (isVisible) {
        return;
      }

      final scrollDown = targetRect.bottom > viewport.bottom - margin;

      await tester.drag(scrollView, Offset(0, scrollDown ? -450 : 450));

      await tester.pump();
    }

    final viewport = tester.getRect(scrollView);
    final targetRect = tester.getRect(target);

    expect(
      targetRect.top,
      greaterThanOrEqualTo(viewport.top),
      reason: 'Profile control is above the visible viewport.',
    );

    expect(
      targetRect.bottom,
      lessThanOrEqualTo(viewport.bottom),
      reason: 'Profile control is below the visible viewport.',
    );
  }

  tearDown(() {
    TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher
        .clearAllTestValues();
  });

  group('AuthenticatedAppShell', () {
    testWidgets('opens Explore by default on mobile', (tester) async {
      await pumpShell(tester);

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Countries visited'), findsOneWidget);
      expect(find.text('Total visits'), findsOneWidget);

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );

      expect(navigationBar.selectedIndex, 0);
    });

    testWidgets('mobile navigation switches between all destinations', (
      tester,
    ) async {
      await pumpShell(tester);

      final destinations = <String, String>{
        'Trips': 'Every journey tells a story.',
        'Statistics': 'Your world, by the numbers.',
      };

      for (final entry in destinations.entries) {
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(entry.key),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.text(entry.value), findsOneWidget);

        if (entry.key == 'Trips') {
          expect(find.text('Your journeys start here'), findsOneWidget);
        }
      }
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Map'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('testMapPage')), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Profile'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Gonçalo'), findsOneWidget);
      expect(find.text('@goncalo'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Explore'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Countries visited'), findsOneWidget);
      expect(find.text('Total visits'), findsOneWidget);
    });

    testWidgets('wide layouts use top navigation', (tester) async {
      await pumpShell(tester, size: const Size(1200, 800));

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(BeenAroundWordmark),
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Trips'));
      await tester.pumpAndSettle();

      expect(find.text('Every journey tells a story.'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Statistics'));
      await tester.pumpAndSettle();

      expect(find.text('Your world, by the numbers.'), findsOneWidget);
    });

    testWidgets('switching layout preserves selected destination', (
      tester,
    ) async {
      await pumpShell(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Trips'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Every journey tells a story.'), findsOneWidget);

      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Every journey tells a story.'), findsOneWidget);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.text('Every journey tells a story.'), findsOneWidget);

      final navigationBar = tester.widget<NavigationBar>(
        find.byType(NavigationBar),
      );

      expect(navigationBar.selectedIndex, 1);
    });

    testWidgets('uses mobile navigation below breakpoint', (tester) async {
      await pumpShell(tester, size: const Size(799, 800));

      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('uses top navigation at breakpoint', (tester) async {
      await pumpShell(tester, size: const Size(800, 800));

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
    });

    testWidgets('Profile displays authenticated user', (tester) async {
      await pumpShell(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Profile'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Gonçalo'), findsOneWidget);
      expect(find.text('@goncalo'), findsOneWidget);
      expect(find.text('Sign Out'), findsOneWidget);
    });

    testWidgets('Profile invokes logout callback', (tester) async {
      var logoutCalls = 0;

      await pumpShell(
        tester,
        onLogout: () async {
          logoutCalls++;
        },
      );

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Profile'),
        ),
      );

      await tester.pumpAndSettle();

      final signOutButton = find.text('Sign Out');

      await bringProfileControlIntoView(tester, signOutButton);

      await tester.tap(signOutButton);
      await tester.pumpAndSettle();

      expect(logoutCalls, 1);
    });
    testWidgets('desktop navigation highlights the selected destination', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(1200, 800));

      final exploreButton = find.ancestor(
        of: find.text('Explore'),
        matching: find.byType(TextButton),
      );

      expect(exploreButton, findsOneWidget);

      final exploreWidget = tester.widget<TextButton>(exploreButton);

      expect(
        exploreWidget.style?.backgroundColor?.resolve({}),
        isNot(Colors.transparent),
      );

      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();

      final tripsButton = find.ancestor(
        of: find.text('Trips'),
        matching: find.byType(TextButton),
      );

      final tripsWidget = tester.widget<TextButton>(tripsButton);

      expect(
        tripsWidget.style?.backgroundColor?.resolve({}),
        isNot(Colors.transparent),
      );

      final updatedExploreWidget = tester.widget<TextButton>(exploreButton);

      expect(
        updatedExploreWidget.style?.backgroundColor?.resolve({}),
        Colors.transparent,
      );
    });
    testWidgets('desktop navigation fits at the breakpoint', (tester) async {
      await pumpShell(tester, size: const Size(800, 800));

      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      expect(tester.takeException(), isNull);
    });
    testWidgets('desktop navigation switches between all destinations', (
      tester,
    ) async {
      await pumpShell(tester, size: const Size(1200, 800));

      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();

      expect(find.text('Every journey tells a story.'), findsOneWidget);

      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('testMapPage')), findsOneWidget);

      await tester.tap(find.text('Statistics'));
      await tester.pumpAndSettle();
      expect(find.text('Your world, by the numbers.'), findsOneWidget);

      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Gonçalo'), findsOneWidget);

      await tester.tap(find.text('Explore'));
      await tester.pumpAndSettle();
      expect(find.text('Countries visited'), findsOneWidget);
      expect(find.text('Total visits'), findsOneWidget);
    });
    testWidgets('Profile defaults to Dark Mode', (tester) async {
      await pumpShell(tester);
      await openProfile(tester);

      expect(themeCubit.state, ThemeMode.dark);

      expect(find.text('Dark'), findsOneWidget);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('System'), findsOneWidget);

      expect(find.byIcon(Icons.check_circle), findsOneWidget);
    });
    testWidgets('Profile allows selecting Light Mode', (tester) async {
      await pumpShell(tester);
      await openProfile(tester);

      await bringProfileControlIntoView(tester, find.text('Light'));

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      // The backend-confirmed preference is the source of truth.
      expect(
        preferencesRepository.preferences.appearance,
        AppearancePreference.light,
      );

      // The application theme follows the confirmed preference.
      expect(themeCubit.state, ThemeMode.light);
    });
    testWidgets('Profile allows selecting System Mode', (tester) async {
      await pumpShell(tester);
      await openProfile(tester);

      await bringProfileControlIntoView(tester, find.text('System'));

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();

      expect(
        preferencesRepository.preferences.appearance,
        AppearancePreference.system,
      );

      expect(themeCubit.state, ThemeMode.system);
    });
    testWidgets('Profile supports switching between all theme modes', (
      tester,
    ) async {
      await pumpShell(tester);
      await openProfile(tester);

      await bringProfileControlIntoView(tester, find.text('Light'));

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      expect(themeCubit.state, ThemeMode.light);

      await bringProfileControlIntoView(tester, find.text('System'));

      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();

      expect(themeCubit.state, ThemeMode.system);

      await bringProfileControlIntoView(tester, find.text('Dark'));

      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();

      expect(themeCubit.state, ThemeMode.dark);

      final repository = ThemePreferenceRepository(
        preferences: SharedPreferencesAsync(),
      );

      expect(await repository.load(), ThemeMode.dark);
    });
    testWidgets(
      'Authenticated theme preference is restored from server preferences',
      (tester) async {
        final storedPreferences = UserPreferences.defaults.copyWith(
          appearance: AppearancePreference.light,
        );

        await pumpShell(tester, initialPreferences: storedPreferences);

        // The preference loaded from the backend must be applied.
        expect(
          preferencesRepository.preferences.appearance,
          AppearancePreference.light,
        );

        expect(themeCubit.state, ThemeMode.light);

        await openProfile(tester);

        expect(find.text('Light'), findsOneWidget);
      },
    );
    testWidgets('Selecting Light Mode updates the application theme', (
      tester,
    ) async {
      await pumpShell(tester);
      await openProfile(tester);

      final profileContext = tester.element(find.text('APPEARANCE'));

      expect(Theme.of(profileContext).brightness, Brightness.dark);
      await bringProfileControlIntoView(tester, find.text('Light'));
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();

      final updatedContext = tester.element(find.text('APPEARANCE'));

      expect(Theme.of(updatedContext).brightness, Brightness.light);

      expect(themeCubit.state, ThemeMode.light);
    });
    testWidgets('Explore displays the country overview', (tester) async {
      await pumpShell(tester);

      expect(find.text('Explore'), findsWidgets);
      expect(find.text('Countries visited'), findsOneWidget);
      expect(find.text('Total visits'), findsOneWidget);
      expect(find.text('No destinations yet'), findsOneWidget);
    });
    testWidgets('iOS compact layout uses adaptive navigation', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      await pumpShell(tester);

      expect(find.byType(AdaptiveScaffold), findsOneWidget);

      final scaffold = tester.widget<AdaptiveScaffold>(
        find.byType(AdaptiveScaffold),
      );

      expect(scaffold.bottomNavigationBar, isNotNull);
      expect(scaffold.bottomNavigationBar!.useNativeBottomBar, isTrue);
      expect(scaffold.bottomNavigationBar!.selectedIndex, 0);

      expect(find.text('Countries visited'), findsOneWidget);

      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('iOS wide layout keeps desktop navigation', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;

      try {
        await pumpShell(tester, size: const Size(1200, 800));

        expect(find.byType(AdaptiveScaffold), findsNothing);
        expect(find.byType(AppBar), findsOneWidget);
        expect(find.byType(NavigationBar), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
    testWidgets('Statistics displays geographic exploration', (tester) async {
      await pumpShell(tester);

      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Statistics'),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Your world, by the numbers.'), findsOneWidget);

      expect(find.byKey(const Key('worldExplorationCard')), findsOneWidget);

      expect(find.text('World'), findsOneWidget);

      await tester.tap(find.byKey(const Key('explorationNext')));

      await tester.pumpAndSettle();

      expect(find.text('Europe'), findsOneWidget);
    });
  });
}
