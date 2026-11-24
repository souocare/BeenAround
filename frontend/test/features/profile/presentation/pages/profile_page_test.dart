import 'package:beenaround/app/theme/theme_cubit.dart';
import 'package:beenaround/app/theme/theme_preference_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/profile/presentation/pages/profile_page.dart';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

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
      BlocProvider.value(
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

    await tester.ensureVisible(find.text('Light'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Light'));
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
}
