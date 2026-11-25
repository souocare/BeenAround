import 'package:beenaround/app/theme/theme_cubit.dart';
import 'package:beenaround/app/theme/theme_preference_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/profile/presentation/pages/profile_page.dart';
import 'package:beenaround/features/statistics/domain/statistics_repository.dart';
import 'package:beenaround/features/statistics/domain/statistics_overview.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  Future<ThemeCubit> pumpProfile(
    WidgetTester tester, {
    required bool isAdmin,
    Future<void> Function()? onLogout,
  }) async {
    final themeCubit = ThemeCubit(
      repository: ThemePreferenceRepository(
        preferences: SharedPreferencesAsync(),
      ),
    );

    addTearDown(themeCubit.close);

    await tester.pumpWidget(
      RepositoryProvider<StatisticsRepository>(
        create: (_) => FakeProfilePageStatisticsRepository(),
        child: BlocProvider.value(
          value: themeCubit,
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

    return themeCubit;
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

  testWidgets('preserves theme selection', (tester) async {
    final themeCubit = await pumpProfile(tester, isAdmin: false);

    final lightOption = find.text('Light');

    // Center the target within its scrollable viewport.
    // This remains valid when settings are added above Appearance.
    await Scrollable.ensureVisible(
      tester.element(lightOption),
      alignment: 0.5,
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
    );

    await tester.pumpAndSettle();

    // Verify that the option is actually tappable.
    final rect = tester.getRect(lightOption);
    final screenHeight =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;

    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(screenHeight));

    await tester.tap(lightOption);
    await tester.pumpAndSettle();

    expect(themeCubit.state, ThemeMode.light);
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
}
