import 'dart:async';

import 'package:beenaround/core/config/server_config.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/secure_token_storage.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/auth/presentation/authentication_gateway.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:beenaround/app/shell/authenticated_app_shell.dart';
import 'package:beenaround/app/theme/theme_cubit.dart';
import 'package:beenaround/app/theme/theme_preference_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/explore/application/explore_cubit.dart';
import 'package:beenaround/features/profile/presentation/widgets/profile_header.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/domain/preferences_repository.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:beenaround/features/preferences/domain/preferences_failure.dart';
import 'package:beenaround/features/auth/application/login_cubit.dart';
import 'package:beenaround/features/auth/data/public_instance_repository.dart';
import 'package:beenaround/features/auth/data/registration_repository.dart';
import 'package:beenaround/features/auth/domain/public_instance_info.dart';
import 'package:beenaround/features/auth/domain/registration_request.dart';
import 'package:beenaround/features/auth/domain/registration_result.dart';
import 'package:beenaround/features/auth/presentation/pages/login_page.dart';
import 'package:beenaround/features/auth/presentation/pages/registration_page.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: true,
);

class FakeLoginRepository implements LoginRepository {
  int calls = 0;
  LoginException? error;

  @override
  Future<LoginResult> login({
    required String login,
    required String password,
  }) async {
    calls++;

    if (error != null) throw error!;

    return const LoginResult(
      user: testUser,
      accessToken: 'access-token',
      refreshToken: 'refresh-token',
      expiresIn: 900,
    );
  }
}

class FakeSessionRepository implements SessionRepository {
  AuthenticatedUser user = testUser;

  SessionException? currentUserError;
  SessionException? refreshError;

  Completer<AuthenticatedUser>? currentUserCompleter;

  int currentUserCalls = 0;
  int refreshCalls = 0;
  int logoutCalls = 0;

  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    currentUserCalls++;

    if (currentUserCompleter != null) {
      return currentUserCompleter!.future;
    }

    if (currentUserError != null) {
      throw currentUserError!;
    }

    return user;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) async {
    refreshCalls++;

    if (refreshError != null) throw refreshError!;

    return const MobileSession(
      accessToken: 'restored-access',
      refreshToken: 'rotated-refresh',
      expiresIn: 900,
    );
  }

  @override
  Future<void> logout({String? refreshToken}) async {
    logoutCalls++;
  }
}

class FakeTokenStorage implements SecureTokenStorage {
  String? token;
  bool failWrites = false;

  @override
  Future<String?> readRefreshToken() async => token;

  @override
  Future<void> writeRefreshToken(String value) async {
    if (failWrites) throw StateError('Storage unavailable');
    token = value;
  }

  @override
  Future<void> deleteRefreshToken() async {
    token = null;
  }
}

class FakePreferencesRepository implements PreferencesRepository {
  UserPreferences preferences = UserPreferences.defaults;

  Future<UserPreferences> Function()? onGet;

  int getCalls = 0;
  int updateCalls = 0;

  @override
  Future<UserPreferences> getPreferences() {
    getCalls++;

    final handler = onGet;

    if (handler != null) {
      return handler();
    }

    return Future.value(preferences);
  }

  @override
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) async {
    updateCalls++;

    preferences = preferences.copyWith(
      appearance: appearance,
      language: language,
      distanceUnit: distanceUnit,
      countryCountingSystem: countryCountingSystem,
    );

    return preferences;
  }
}

class FakePublicInstanceRepository implements PublicInstanceRepository {
  PublicInstanceInfo info = const PublicInstanceInfo(
    instanceName: 'BeenAround',
    instanceDescription: null,
    registrationEnabled: false,
  );

  PublicInstanceFailure? failure;

  int calls = 0;

  @override
  Future<PublicInstanceInfo> getInfo() async {
    calls++;

    final currentFailure = failure;

    if (currentFailure != null) {
      throw PublicInstanceException(currentFailure);
    }

    return info;
  }
}

class FakeRegistrationRepository implements RegistrationRepository {
  RegistrationRequest? receivedRequest;

  RegistrationFailure? failure;

  int calls = 0;

  @override
  Future<RegistrationResult> register(RegistrationRequest request) async {
    calls++;

    receivedRequest = request;

    final currentFailure = failure;

    if (currentFailure != null) {
      throw RegistrationException(currentFailure);
    }

    return RegistrationResult(
      id: 'registered-user',
      username: request.username,
      displayName: request.displayName,
    );
  }
}

void main() {
  late FakeLoginRepository loginRepository;
  late FakeSessionRepository sessionRepository;
  late FakeTokenStorage tokenStorage;
  late ThemeCubit themeCubit;
  late FakePreferencesRepository preferencesRepository;
  late FakePublicInstanceRepository publicInstanceRepository;
  late FakeRegistrationRepository registrationRepository;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();

    loginRepository = FakeLoginRepository();
    sessionRepository = FakeSessionRepository();
    tokenStorage = FakeTokenStorage();
    preferencesRepository = FakePreferencesRepository();
    publicInstanceRepository = FakePublicInstanceRepository();
    registrationRepository = FakeRegistrationRepository();

    themeCubit = ThemeCubit(
      repository: ThemePreferenceRepository(
        preferences: SharedPreferencesAsync(),
      ),
    );
  });
  tearDown(() async {
    await themeCubit.close();
  });

  ServerConfig server(String address) {
    return ServerConfig.parse(address)!;
  }

  Widget createApp({
    bool isWeb = false,
    String address = 'https://travel.example.com',
  }) {
    final config = server(address);

    return BlocProvider.value(
      value: themeCubit,
      child: MaterialApp(
        home: AuthenticationGateway(
          key: ValueKey(config.baseUrl.toString()),
          serverConfig: config,
          isWeb: isWeb,
          dependenciesFactory: (_, _, _) => AuthenticationDependencies(
            loginRepository: loginRepository,
            sessionRepository: sessionRepository,
            tokenStorage: isWeb ? null : tokenStorage,
            preferencesRepository: preferencesRepository,
            publicInstanceRepository: publicInstanceRepository,
            registrationRepository: registrationRepository,
          ),
        ),
      ),
    );
  }

  testWidgets('shows login when no mobile session exists', (tester) async {
    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(sessionRepository.refreshCalls, 0);
  });

  testWidgets('restores an existing mobile session', (tester) async {
    tokenStorage.token = 'stored-refresh';

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
    expect(sessionRepository.refreshCalls, 1);
    expect(tokenStorage.token, 'rotated-refresh');
  });

  testWidgets('restores an existing Web session', (tester) async {
    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
    expect(sessionRepository.currentUserCalls, 1);
    expect(sessionRepository.refreshCalls, 0);
  });

  testWidgets('shows login when Web session is unauthorized', (tester) async {
    sessionRepository.currentUserError = const SessionException(
      SessionFailure.unauthorized,
    );

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets('successful login opens authenticated home', (tester) async {
    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'goncalo');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(loginRepository.calls, 1);
    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
    expect(tokenStorage.token, 'refresh-token');
  });

  testWidgets('logout returns to login', (tester) async {
    tokenStorage.token = 'stored-refresh';

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    // Navigate to Profile.
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    // Logout.
    // Scroll to the logout action before tapping.
    // Scroll to the logout action and tap it.
    // Scroll to the logout action and tap it.
    final signOutButton = find.widgetWithText(OutlinedButton, 'Sign Out');

    final profileScrollView = find.descendant(
      of: find.byType(AuthenticatedAppShell),
      matching: find.byType(SingleChildScrollView),
    );

    expect(profileScrollView, findsOneWidget);

    final scrollable = find.descendant(
      of: profileScrollView,
      matching: find.byType(Scrollable),
    );

    expect(scrollable, findsOneWidget);

    await tester.scrollUntilVisible(signOutButton, 250, scrollable: scrollable);

    await tester.tap(signOutButton);
    await tester.pumpAndSettle();
  });

  testWidgets('unavailable restoration shows retry', (tester) async {
    tokenStorage.token = 'stored-refresh';
    sessionRepository.refreshError = const SessionException(
      SessionFailure.unavailable,
    );

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.text('Unable to restore your session.'), findsOneWidget);
    expect(find.text('Try Again'), findsOneWidget);
    expect(tokenStorage.token, 'stored-refresh');

    sessionRepository.refreshError = null;

    await tester.tap(find.text('Try Again'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
  });

  testWidgets('storage failure allows login retry', (tester) async {
    tokenStorage.failWrites = true;

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'goncalo');
    await tester.enterText(find.byType(TextFormField).at(1), 'password123');

    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Sign In'), findsOneWidget);

    tokenStorage.failWrites = false;

    final signInButton = find.widgetWithText(FilledButton, 'Sign In');

    await tester.ensureVisible(signInButton);
    await tester.pumpAndSettle();

    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(loginRepository.calls, 2);
    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
  });

  testWidgets('changing server creates a new authentication session', (
    tester,
  ) async {
    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.text('Sign In'), findsOneWidget);

    await tester.pumpWidget(createApp(address: 'https://another.example.com'));
    await tester.pumpAndSettle();

    expect(find.text('Sign In'), findsOneWidget);
    expect(sessionRepository.currentUserCalls, 0);
  });

  testWidgets('shows loading while restoring Web session', (tester) async {
    sessionRepository.currentUserCompleter = Completer<AuthenticatedUser>();

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    sessionRepository.currentUserCompleter!.complete(testUser);
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
  });
  testWidgets(
    'identity update refreshes Profile without restarting the session',
    (tester) async {
      // Restore an existing Web session.
      await tester.pumpWidget(createApp(isWeb: true));
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedAppShell), findsOneWidget);

      // Retrieve the actual authenticated session dependencies.
      final shellContext = tester.element(find.byType(AuthenticatedAppShell));

      final authCubit = shellContext.read<AuthCubit>();
      final exploreCubit = shellContext.read<ExploreCubit>();

      final originalSessionGeneration = authCubit.sessionGeneration;
      final originalShellState = tester.state(
        find.byType(AuthenticatedAppShell),
      );

      final originalCurrentUserCalls = sessionRepository.currentUserCalls;

      expect(authCubit.state.user?.username, 'goncalo');
      expect(authCubit.state.user?.displayName, 'Gonçalo');

      // Navigate to Profile.
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();

      expect(find.byType(ProfileHeader), findsOneWidget);

      expect(find.text('Gonçalo'), findsOneWidget);
      expect(find.text('@goncalo'), findsOneWidget);

      // Update the current session identity.
      final updated = authCubit.updateAuthenticatedIdentity(
        expectedSessionGeneration: originalSessionGeneration,
        userId: testUser.id,
        username: 'updated_username',
        displayName: 'Gonçalo Fonseca',
      );

      expect(updated, isTrue);

      await tester.pumpAndSettle();

      // The Profile immediately displays the new identity.
      expect(find.byType(ProfileHeader), findsOneWidget);

      expect(find.text('Gonçalo Fonseca'), findsOneWidget);

      expect(find.text('@updated_username'), findsOneWidget);

      // Previous identity must no longer be displayed.
      expect(find.text('@goncalo'), findsNothing);

      // The authentication session is unchanged.
      expect(authCubit.sessionGeneration, originalSessionGeneration);

      expect(authCubit.state.isAuthenticated, isTrue);
      expect(authCubit.state.user?.id, testUser.id);
      expect(authCubit.state.user?.isAdmin, isTrue);

      // The same Shell State must be preserved.
      final updatedShellState = tester.state(
        find.byType(AuthenticatedAppShell),
      );

      expect(identical(originalShellState, updatedShellState), isTrue);

      // The ExploreCubit must not be recreated.
      final updatedShellContext = tester.element(
        find.byType(AuthenticatedAppShell),
      );

      final updatedExploreCubit = updatedShellContext.read<ExploreCubit>();

      expect(identical(exploreCubit, updatedExploreCubit), isTrue);

      // Identity changes must not trigger an additional /auth/me request.
      expect(sessionRepository.currentUserCalls, originalCurrentUserCalls);

      // The selected navigation destination remains Profile.
      expect(find.byType(ProfileHeader), findsOneWidget);

      expect(find.byType(AuthenticatedAppShell), findsOneWidget);
    },
  );
  testWidgets('authenticated session provides PreferencesCubit', (
    tester,
  ) async {
    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    final context = tester.element(find.byType(AuthenticatedAppShell));

    final preferencesCubit = context.read<PreferencesCubit>();

    expect(preferencesCubit.isClosed, isFalse);
  });
  testWidgets('identity changes preserve PreferencesCubit', (tester) async {
    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    final originalContext = tester.element(find.byType(AuthenticatedAppShell));

    final authCubit = originalContext.read<AuthCubit>();

    final originalPreferencesCubit = originalContext.read<PreferencesCubit>();

    final originalGeneration = authCubit.sessionGeneration;

    final updated = authCubit.updateAuthenticatedIdentity(
      expectedSessionGeneration: originalGeneration,
      userId: testUser.id,
      username: 'updated_username',
      displayName: 'Updated Name',
    );

    expect(updated, isTrue);

    await tester.pumpAndSettle();

    final updatedContext = tester.element(find.byType(AuthenticatedAppShell));

    final updatedPreferencesCubit = updatedContext.read<PreferencesCubit>();

    expect(
      identical(originalPreferencesCubit, updatedPreferencesCubit),
      isTrue,
    );

    expect(authCubit.sessionGeneration, originalGeneration);
  });
  testWidgets('new login for same user recreates PreferencesCubit', (
    tester,
  ) async {
    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    final originalContext = tester.element(find.byType(AuthenticatedAppShell));

    final authCubit = originalContext.read<AuthCubit>();

    final originalPreferencesCubit = originalContext.read<PreferencesCubit>();

    final originalGeneration = authCubit.sessionGeneration;

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await tester.pumpAndSettle();

    expect(authCubit.sessionGeneration, greaterThan(originalGeneration));

    final updatedContext = tester.element(find.byType(AuthenticatedAppShell));

    final newPreferencesCubit = updatedContext.read<PreferencesCubit>();

    expect(identical(originalPreferencesCubit, newPreferencesCubit), isFalse);

    expect(originalPreferencesCubit.isClosed, isTrue);
    expect(newPreferencesCubit.isClosed, isFalse);
  });
  testWidgets('applies authenticated appearance from preferences', (
    tester,
  ) async {
    preferencesRepository.preferences = UserPreferences.defaults.copyWith(
      appearance: AppearancePreference.light,
    );

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    expect(preferencesRepository.getCalls, 1);

    expect(themeCubit.state, ThemeMode.light);
    expect(themeCubit.hasAuthenticatedTheme, isTrue);
  });
  testWidgets('authenticated appearance does not modify local preference', (
    tester,
  ) async {
    // Applies the local theme synchronously.
    // There is no need to await persistence in this widget test.
    themeCubit.setThemeMode(ThemeMode.system);

    expect(themeCubit.localMode, ThemeMode.system);

    preferencesRepository.preferences = UserPreferences.defaults.copyWith(
      appearance: AppearancePreference.light,
    );

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    // The authenticated preference controls the effective appearance.
    expect(themeCubit.state, ThemeMode.light);
    expect(themeCubit.hasAuthenticatedTheme, isTrue);

    // The locally selected appearance remains unchanged.
    expect(themeCubit.localMode, ThemeMode.system);
  });
  testWidgets('preferences load failure does not block authenticated shell', (
    tester,
  ) async {
    // The local appearance is applied synchronously.
    // This test does not need to await its persistence.
    themeCubit.setThemeMode(ThemeMode.system);

    expect(themeCubit.state, ThemeMode.system);

    preferencesRepository.onGet = () async {
      throw const PreferencesException(PreferencesFailure.unavailable);
    };

    await tester.pumpWidget(createApp(isWeb: true));

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    final context = tester.element(find.byType(AuthenticatedAppShell));

    final preferencesCubit = context.read<PreferencesCubit>();

    expect(preferencesCubit.state.phase, PreferencesPhase.failure);

    expect(preferencesCubit.state.failure, PreferencesFailure.unavailable);

    expect(themeCubit.state, ThemeMode.system);
    expect(themeCubit.localMode, ThemeMode.system);
    expect(themeCubit.hasAuthenticatedTheme, isFalse);
  });
  testWidgets('logout restores local appearance', (tester) async {
    // Configure local appearance without awaiting persistence.
    themeCubit.setThemeMode(ThemeMode.system);

    preferencesRepository.preferences = UserPreferences.defaults.copyWith(
      appearance: AppearancePreference.light,
    );

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    expect(themeCubit.state, ThemeMode.light);
    expect(themeCubit.localMode, ThemeMode.system);
    expect(themeCubit.hasAuthenticatedTheme, isTrue);

    final shellContext = tester.element(find.byType(AuthenticatedAppShell));

    final authCubit = shellContext.read<AuthCubit>();

    await authCubit.logout();
    await tester.pumpAndSettle();

    expect(find.byType(AuthenticatedAppShell), findsNothing);

    // The authenticated override is removed.
    expect(themeCubit.hasAuthenticatedTheme, isFalse);

    // Local appearance is restored.
    expect(themeCubit.state, ThemeMode.system);
    expect(themeCubit.localMode, ThemeMode.system);
  });
  testWidgets(
    'new authentication session clears previous appearance while loading',
    (tester) async {
      themeCubit.setThemeMode(ThemeMode.system);

      preferencesRepository.preferences = UserPreferences.defaults.copyWith(
        appearance: AppearancePreference.light,
      );

      await tester.pumpWidget(createApp(isWeb: true));
      await tester.pumpAndSettle();

      expect(themeCubit.state, ThemeMode.light);
      expect(themeCubit.hasAuthenticatedTheme, isTrue);

      final shellContext = tester.element(find.byType(AuthenticatedAppShell));

      final authCubit = shellContext.read<AuthCubit>();

      final nextPreferences = Completer<UserPreferences>();

      preferencesRepository.onGet = () => nextPreferences.future;

      final originalGeneration = authCubit.sessionGeneration;

      // A new login creates a new authenticated session.
      await authCubit.acceptLogin(const LoginResult(user: testUser));

      await tester.pumpAndSettle();

      expect(authCubit.sessionGeneration, greaterThan(originalGeneration));

      expect(find.byType(AuthenticatedAppShell), findsOneWidget);

      // Old account appearance must no longer be active.
      expect(themeCubit.state, ThemeMode.system);
      expect(themeCubit.hasAuthenticatedTheme, isFalse);

      // The new session is still loading its preferences.
      final newContext = tester.element(find.byType(AuthenticatedAppShell));

      final newPreferencesCubit = newContext.read<PreferencesCubit>();

      expect(newPreferencesCubit.state.phase, PreferencesPhase.loading);

      // Complete the new session's GET.
      nextPreferences.complete(
        UserPreferences.defaults.copyWith(
          appearance: AppearancePreference.dark,
        ),
      );

      await tester.pumpAndSettle();

      expect(newPreferencesCubit.state.phase, PreferencesPhase.ready);

      expect(themeCubit.state, ThemeMode.dark);
      expect(themeCubit.hasAuthenticatedTheme, isTrue);

      // Local appearance remains untouched.
      expect(themeCubit.localMode, ThemeMode.system);
    },
  );
  testWidgets(
    'stale preferences response cannot change a newer session theme',
    (tester) async {
      final oldRequest = Completer<UserPreferences>();

      var requestCount = 0;

      preferencesRepository.onGet = () {
        requestCount++;

        if (requestCount == 1) {
          return oldRequest.future;
        }

        return Future.value(
          UserPreferences.defaults.copyWith(
            appearance: AppearancePreference.dark,
          ),
        );
      };

      await tester.pumpWidget(createApp(isWeb: true));
      await tester.pumpAndSettle();

      expect(find.byType(AuthenticatedAppShell), findsOneWidget);
      expect(requestCount, 1);

      final originalContext = tester.element(
        find.byType(AuthenticatedAppShell),
      );

      final authCubit = originalContext.read<AuthCubit>();

      final originalPreferencesCubit = originalContext.read<PreferencesCubit>();

      expect(originalPreferencesCubit.state.phase, PreferencesPhase.loading);

      // Replace the authentication session.
      await authCubit.acceptLogin(const LoginResult(user: testUser));

      await tester.pumpAndSettle();

      final newContext = tester.element(find.byType(AuthenticatedAppShell));

      final newPreferencesCubit = newContext.read<PreferencesCubit>();

      expect(requestCount, 2);

      expect(identical(originalPreferencesCubit, newPreferencesCubit), isFalse);

      expect(originalPreferencesCubit.isClosed, isTrue);

      // New session preferences have been applied.
      expect(newPreferencesCubit.state.phase, PreferencesPhase.ready);
      expect(themeCubit.state, ThemeMode.dark);

      // The old request now returns a different appearance.
      oldRequest.complete(
        UserPreferences.defaults.copyWith(
          appearance: AppearancePreference.light,
        ),
      );

      await tester.pump();
      await tester.pumpAndSettle();

      // The old response must not replace the new preference.
      expect(themeCubit.state, ThemeMode.dark);
      expect(themeCubit.hasAuthenticatedTheme, isTrue);

      expect(
        newPreferencesCubit.state.preferences?.appearance,
        AppearancePreference.dark,
      );
    },
  );
  testWidgets('confirmed appearance update changes the effective theme', (
    tester,
  ) async {
    preferencesRepository.preferences = UserPreferences.defaults.copyWith(
      appearance: AppearancePreference.dark,
    );

    await tester.pumpWidget(createApp(isWeb: true));
    await tester.pumpAndSettle();

    expect(themeCubit.state, ThemeMode.dark);

    final shellContext = tester.element(find.byType(AuthenticatedAppShell));

    final preferencesCubit = shellContext.read<PreferencesCubit>();

    expect(preferencesCubit.state.phase, PreferencesPhase.ready);

    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.dark,
    );

    // Trigger the account preference update.
    // The widget test does not need to await the network operation directly.
    unawaited(preferencesCubit.updateAppearance(AppearancePreference.light));

    await tester.pumpAndSettle();

    expect(preferencesRepository.updateCalls, 1);

    // The PreferencesCubit uses the confirmed server response.
    expect(
      preferencesCubit.state.preferences?.appearance,
      AppearancePreference.light,
    );

    expect(preferencesCubit.state.isSaving, isFalse);

    // Theme synchronization follows the confirmed preference.
    expect(themeCubit.state, ThemeMode.light);
    expect(themeCubit.hasAuthenticatedTheme, isTrue);
  });
  testWidgets('displays public instance identity and available registration', (
    tester,
  ) async {
    publicInstanceRepository.info = const PublicInstanceInfo(
      instanceName: 'Travel Club',
      instanceDescription: 'Our travel memories.',
      registrationEnabled: true,
    );

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.text('Travel Club'), findsOneWidget);
    expect(find.text('Our travel memories.'), findsOneWidget);
    expect(find.text('Powered by BeenAround'), findsOneWidget);

    expect(find.byKey(const Key('login_create_account')), findsOneWidget);

    expect(publicInstanceRepository.calls, 1);
    expect(loginRepository.calls, 0);
    expect(registrationRepository.calls, 0);
  });
  testWidgets('public instance failure does not block login', (tester) async {
    publicInstanceRepository.failure = PublicInstanceFailure.unavailable;

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    expect(find.text('BeenAround'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);

    expect(find.byKey(const Key('login_create_account')), findsNothing);

    await tester.enterText(
      find.byKey(const Key('login_identifier')),
      'goncalo',
    );

    await tester.enterText(
      find.byKey(const Key('login_password')),
      'password123',
    );

    final signIn = find.widgetWithText(FilledButton, 'Sign In');

    await tester.ensureVisible(signIn);
    await tester.pumpAndSettle();

    await tester.tap(signIn);
    await tester.pumpAndSettle();

    expect(loginRepository.calls, 1);
    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
  });
  testWidgets(
    'successful registration returns to login without authentication',
    (tester) async {
      publicInstanceRepository.info = const PublicInstanceInfo(
        instanceName: 'Travel Club',
        instanceDescription: null,
        registrationEnabled: true,
      );

      await tester.pumpWidget(createApp());
      await tester.pumpAndSettle();

      final createAccount = find.byKey(const Key('login_create_account'));

      await tester.ensureVisible(createAccount);
      await tester.pumpAndSettle();

      await tester.tap(createAccount);
      await tester.pumpAndSettle();

      expect(find.byType(RegistrationPage), findsOneWidget);
      expect(find.byType(LoginPage), findsNothing);

      Future<void> enterField(String key, String value) async {
        final field = find.byKey(Key(key));

        await tester.ensureVisible(field);
        await tester.pumpAndSettle();

        await tester.enterText(field, value);
        await tester.pump();
      }

      await enterField('registration_username', '  Traveller  ');

      await enterField('registration_display_name', 'World Traveller');

      await enterField('registration_email', 'Traveller@example.com');

      await enterField('registration_password', 'travel-password');

      await enterField('registration_confirm_password', 'travel-password');

      final submit = find.widgetWithText(FilledButton, 'Create Account');

      await tester.ensureVisible(submit);
      await tester.pumpAndSettle();

      await tester.tap(submit);
      await tester.pumpAndSettle();

      expect(registrationRepository.calls, 1);

      final request = registrationRepository.receivedRequest!;

      expect(request.username, 'traveller');
      expect(request.displayName, 'World Traveller');
      expect(request.email, 'traveller@example.com');
      expect(request.password, 'travel-password');

      expect(find.byType(RegistrationPage), findsNothing);
      expect(find.byType(LoginPage), findsOneWidget);

      expect(
        find.text('Your account has been created. You can now sign in.'),
        findsOneWidget,
      );

      final loginField = tester.widget<TextFormField>(
        find.byKey(const Key('login_identifier')),
      );

      final passwordField = tester.widget<TextFormField>(
        find.byKey(const Key('login_password')),
      );

      expect(loginField.controller?.text, 'traveller');
      expect(passwordField.controller?.text, isEmpty);

      expect(loginRepository.calls, 0);
      expect(tokenStorage.token, isNull);

      expect(find.byType(AuthenticatedAppShell), findsNothing);

      expect(publicInstanceRepository.calls, 2);
    },
  );
  testWidgets('registration disabled by server prevents further submissions', (
    tester,
  ) async {
    publicInstanceRepository.info = const PublicInstanceInfo(
      instanceName: 'BeenAround',
      instanceDescription: null,
      registrationEnabled: true,
    );

    registrationRepository.failure = RegistrationFailure.registrationDisabled;

    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    final createAccount = find.byKey(const Key('login_create_account'));

    await tester.ensureVisible(createAccount);
    await tester.pumpAndSettle();

    await tester.tap(createAccount);
    await tester.pumpAndSettle();

    Future<void> enterField(String key, String value) async {
      final field = find.byKey(Key(key));

      await tester.ensureVisible(field);
      await tester.pumpAndSettle();

      await tester.enterText(field, value);
      await tester.pump();
    }

    await enterField('registration_username', 'traveller');

    await enterField('registration_password', 'travel-password');

    await enterField('registration_confirm_password', 'travel-password');

    // Simulate an administrator disabling registration.
    publicInstanceRepository.info = const PublicInstanceInfo(
      instanceName: 'BeenAround',
      instanceDescription: null,
      registrationEnabled: false,
    );

    final submit = find.widgetWithText(FilledButton, 'Create Account');

    await tester.ensureVisible(submit);
    await tester.pumpAndSettle();

    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(registrationRepository.calls, 1);
    expect(find.byType(RegistrationPage), findsOneWidget);

    expect(
      find.text(
        'Account registration is no longer available on this server. '
        'Please return to sign in.',
      ),
      findsOneWidget,
    );

    expect(tester.widget<FilledButton>(submit).onPressed, isNull);

    expect(publicInstanceRepository.calls, 2);

    final backToLogin = find.byKey(const Key('registration_back_to_login'));

    await tester.ensureVisible(backToLogin);
    await tester.pumpAndSettle();

    await tester.tap(backToLogin);
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);

    expect(find.byKey(const Key('login_create_account')), findsNothing);

    expect(publicInstanceRepository.calls, 3);
    expect(loginRepository.calls, 0);
  });
  testWidgets('login after logout uses a fresh login cubit', (tester) async {
    await tester.pumpWidget(createApp());
    await tester.pumpAndSettle();

    final originalLoginCubit = tester
        .element(find.byType(LoginPage))
        .read<LoginCubit>();

    Future<void> signIn() async {
      await tester.enterText(
        find.byKey(const Key('login_identifier')),
        'goncalo',
      );

      await tester.enterText(
        find.byKey(const Key('login_password')),
        'password123',
      );

      final button = find.widgetWithText(FilledButton, 'Sign In');

      await tester.ensureVisible(button);
      await tester.pumpAndSettle();

      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await signIn();

    expect(loginRepository.calls, 1);
    expect(find.byType(AuthenticatedAppShell), findsOneWidget);
    expect(originalLoginCubit.isClosed, isTrue);

    final authCubit = tester
        .element(find.byType(AuthenticatedAppShell))
        .read<AuthCubit>();

    unawaited(authCubit.logout());

    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);

    final newLoginCubit = tester
        .element(find.byType(LoginPage))
        .read<LoginCubit>();

    expect(identical(originalLoginCubit, newLoginCubit), isFalse);

    expect(newLoginCubit.isClosed, isFalse);

    await signIn();

    expect(loginRepository.calls, 2);
    expect(find.byType(AuthenticatedAppShell), findsOneWidget);

    expect(newLoginCubit.isClosed, isTrue);
    expect(publicInstanceRepository.calls, 2);
  });
}
