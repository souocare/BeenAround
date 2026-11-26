import 'dart:async';

import 'package:beenaround/features/auth/application/auth_cubit.dart';
import 'package:beenaround/features/auth/data/login_repository.dart';
import 'package:beenaround/features/auth/data/session_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/auth/domain/mobile_session.dart';
import 'package:beenaround/features/preferences/application/preferences_cubit.dart';
import 'package:beenaround/features/preferences/application/preferences_state.dart';
import 'package:beenaround/features/preferences/domain/preferences_failure.dart';
import 'package:beenaround/features/preferences/domain/preferences_repository.dart';
import 'package:beenaround/features/preferences/domain/user_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

const testUser = AuthenticatedUser(
  id: 'user-1',
  username: 'goncalo',
  displayName: 'Gonçalo',
  isAdmin: false,
);

const secondUser = AuthenticatedUser(
  id: 'user-2',
  username: 'anotheruser',
  displayName: 'Another User',
  isAdmin: false,
);

const customizedPreferences = UserPreferences(
  appearance: AppearancePreference.light,
  language: LanguagePreference.en,
  distanceUnit: DistanceUnit.mi,
  countryCountingSystem: CountryCountingSystem.un195,
);

class FakePreferencesRepository implements PreferencesRepository {
  Future<UserPreferences> Function()? onGet;

  Future<UserPreferences> Function({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  })?
  onUpdate;

  int getCalls = 0;
  int updateCalls = 0;

  @override
  Future<UserPreferences> getPreferences() {
    getCalls++;

    final handler = onGet;

    if (handler == null) {
      throw UnimplementedError('Get handler not configured.');
    }

    return handler();
  }

  @override
  Future<UserPreferences> updatePreferences({
    AppearancePreference? appearance,
    LanguagePreference? language,
    DistanceUnit? distanceUnit,
    CountryCountingSystem? countryCountingSystem,
  }) {
    updateCalls++;

    final handler = onUpdate;

    if (handler == null) {
      throw UnimplementedError('Update handler not configured.');
    }

    return handler(
      appearance: appearance,
      language: language,
      distanceUnit: distanceUnit,
      countryCountingSystem: countryCountingSystem,
    );
  }
}

class FakeSessionRepository implements SessionRepository {
  @override
  Future<AuthenticatedUser> getCurrentUser({String? accessToken}) async {
    return testUser;
  }

  @override
  Future<MobileSession> refreshMobileSession(String refreshToken) {
    throw UnimplementedError();
  }

  @override
  Future<void> logout({String? refreshToken}) async {}
}

void main() {
  late FakePreferencesRepository repository;
  late AuthCubit authCubit;
  late PreferencesCubit cubit;

  setUp(() async {
    repository = FakePreferencesRepository();

    authCubit = AuthCubit(
      sessionRepository: FakeSessionRepository(),
      tokenStorage: null,
      isWeb: true,
    );

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    cubit = PreferencesCubit(repository: repository, authCubit: authCubit);
  });

  tearDown(() async {
    await cubit.close();
    await authCubit.close();
  });

  test('starts without preferences', () {
    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('loads preferences successfully', () async {
    repository.onGet = () async => customizedPreferences;

    await cubit.loadPreferences();

    expect(cubit.state.phase, PreferencesPhase.ready);
    expect(cubit.state.preferences, customizedPreferences);
    expect(repository.getCalls, 1);
  });

  test('loading failure exposes typed error', () async {
    repository.onGet = () async {
      throw const PreferencesException(PreferencesFailure.unavailable);
    };

    await cubit.loadPreferences();

    expect(cubit.state.phase, PreferencesPhase.failure);
    expect(cubit.state.failure, PreferencesFailure.unavailable);
    expect(cubit.state.preferences, isNull);
  });

  test('loading can be retried after failure', () async {
    var calls = 0;

    repository.onGet = () async {
      calls++;

      if (calls == 1) {
        throw const PreferencesException(PreferencesFailure.unavailable);
      }

      return customizedPreferences;
    };

    await cubit.loadPreferences();

    expect(cubit.state.phase, PreferencesPhase.failure);

    await cubit.loadPreferences();

    expect(cubit.state.phase, PreferencesPhase.ready);
    expect(cubit.state.preferences, customizedPreferences);
    expect(repository.getCalls, 2);
  });

  test('successful appearance update uses confirmed response', () async {
    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          expect(appearance, AppearancePreference.light);
          expect(language, isNull);
          expect(distanceUnit, isNull);

          return customizedPreferences;
        };

    await cubit.loadPreferences();
    await cubit.updateAppearance(AppearancePreference.light);

    expect(cubit.state.preferences, customizedPreferences);
    expect(cubit.state.isSaving, isFalse);
    expect(repository.updateCalls, 1);
  });

  test('distance update preserves other preferences', () async {
    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          expect(appearance, isNull);
          expect(language, isNull);
          expect(distanceUnit, DistanceUnit.mi);

          return UserPreferences.defaults.copyWith(
            distanceUnit: DistanceUnit.mi,
          );
        };

    await cubit.loadPreferences();
    await cubit.updateDistanceUnit(DistanceUnit.mi);

    expect(cubit.state.preferences?.distanceUnit, DistanceUnit.mi);
    expect(cubit.state.preferences?.appearance, AppearancePreference.dark);
  });

  test('unchanged preference does not send PATCH', () async {
    repository.onGet = () async => UserPreferences.defaults;

    await cubit.loadPreferences();

    await cubit.updateAppearance(AppearancePreference.dark);

    expect(repository.updateCalls, 0);
  });

  test('update failure preserves confirmed preferences', () async {
    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          throw const PreferencesException(PreferencesFailure.unavailable);
        };

    await cubit.loadPreferences();
    await cubit.updateAppearance(AppearancePreference.light);

    expect(cubit.state.phase, PreferencesPhase.ready);
    expect(cubit.state.preferences, UserPreferences.defaults);
    expect(cubit.state.actionFailure, PreferencesFailure.unavailable);
    expect(cubit.state.isSaving, isFalse);
  });

  test('concurrent updates are blocked', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          return pending.future;
        };

    await cubit.loadPreferences();

    final first = cubit.updateAppearance(AppearancePreference.light);

    expect(cubit.state.isSaving, isTrue);

    await cubit.updateDistanceUnit(DistanceUnit.mi);

    expect(repository.updateCalls, 1);

    pending.complete(
      UserPreferences.defaults.copyWith(appearance: AppearancePreference.light),
    );

    await first;

    expect(cubit.state.isSaving, isFalse);
    expect(cubit.state.preferences?.appearance, AppearancePreference.light);
    expect(cubit.state.preferences?.distanceUnit, DistanceUnit.km);
  });

  test('logout clears authenticated preferences', () async {
    repository.onGet = () async => customizedPreferences;

    await cubit.loadPreferences();

    expect(cubit.state.preferences, customizedPreferences);

    await authCubit.logout();

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('switching users clears preferences', () async {
    repository.onGet = () async => customizedPreferences;

    await cubit.loadPreferences();

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('new login for same user clears previous preferences', () async {
    repository.onGet = () async => customizedPreferences;

    await cubit.loadPreferences();

    await authCubit.acceptLogin(const LoginResult(user: testUser));

    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('stale load cannot overwrite new authentication', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () => pending.future;

    final operation = cubit.loadPreferences();

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    pending.complete(customizedPreferences);

    await operation;

    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('stale update cannot overwrite new authentication', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) =>
            pending.future;

    await cubit.loadPreferences();

    final operation = cubit.updateAppearance(AppearancePreference.light);

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    pending.complete(customizedPreferences);

    await operation;

    expect(cubit.state.phase, PreferencesPhase.initial);
    expect(cubit.state.preferences, isNull);
  });

  test('cannot update before preferences are loaded', () async {
    await cubit.updateAppearance(AppearancePreference.light);

    expect(repository.updateCalls, 0);
  });
  test('country counting update uses server-confirmed response', () async {
    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          expect(appearance, isNull);
          expect(language, isNull);
          expect(distanceUnit, isNull);
          expect(countryCountingSystem, CountryCountingSystem.un197);

          return UserPreferences.defaults.copyWith(
            countryCountingSystem: CountryCountingSystem.un197,
          );
        };

    await cubit.loadPreferences();

    await cubit.updateCountryCountingSystem(CountryCountingSystem.un197);

    expect(repository.updateCalls, 1);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );

    expect(cubit.state.preferences?.appearance, AppearancePreference.dark);
    expect(cubit.state.preferences?.language, LanguagePreference.en);
    expect(cubit.state.preferences?.distanceUnit, DistanceUnit.km);
    expect(cubit.state.isSaving, isFalse);
  });
  test('unchanged country counting system skips repository update', () async {
    repository.onGet = () async => UserPreferences.defaults;

    await cubit.loadPreferences();

    await cubit.updateCountryCountingSystem(CountryCountingSystem.un195);

    expect(repository.updateCalls, 0);
    expect(cubit.state.preferences, UserPreferences.defaults);
    expect(cubit.state.isSaving, isFalse);
  });
  test('country counting update waits for server confirmation', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) {
          expect(countryCountingSystem, CountryCountingSystem.un197);
          return pending.future;
        };

    await cubit.loadPreferences();

    final operation = cubit.updateCountryCountingSystem(
      CountryCountingSystem.un197,
    );

    expect(cubit.state.isSaving, isTrue);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un195,
    );

    pending.complete(
      UserPreferences.defaults.copyWith(
        countryCountingSystem: CountryCountingSystem.un197,
      ),
    );

    await operation;

    expect(cubit.state.isSaving, isFalse);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );
  });
  test('failed country counting update preserves confirmed value', () async {
    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) async {
          throw const PreferencesException(PreferencesFailure.unavailable);
        };

    await cubit.loadPreferences();

    await cubit.updateCountryCountingSystem(
      CountryCountingSystem.allTerritories,
    );

    expect(cubit.state.phase, PreferencesPhase.ready);

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un195,
    );

    expect(cubit.state.actionFailure, PreferencesFailure.unavailable);
    expect(cubit.state.isSaving, isFalse);
  });
  test('stale country counting update cannot overwrite new session', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) =>
            pending.future;

    await cubit.loadPreferences();

    final operation = cubit.updateCountryCountingSystem(
      CountryCountingSystem.un197,
    );

    await authCubit.acceptLogin(const LoginResult(user: secondUser));

    pending.complete(
      UserPreferences.defaults.copyWith(
        countryCountingSystem: CountryCountingSystem.un197,
      ),
    );

    await operation;

    expect(cubit.state.preferences, isNull);
    expect(cubit.state.phase, PreferencesPhase.initial);
  });
  test('country counting update blocks concurrent updates', () async {
    final pending = Completer<UserPreferences>();

    repository.onGet = () async => UserPreferences.defaults;

    repository.onUpdate =
        ({appearance, language, distanceUnit, countryCountingSystem}) =>
            pending.future;

    await cubit.loadPreferences();

    final first = cubit.updateCountryCountingSystem(
      CountryCountingSystem.un197,
    );

    expect(cubit.state.isSaving, isTrue);

    await cubit.updateDistanceUnit(DistanceUnit.mi);

    expect(repository.updateCalls, 1);

    pending.complete(
      UserPreferences.defaults.copyWith(
        countryCountingSystem: CountryCountingSystem.un197,
      ),
    );

    await first;

    expect(
      cubit.state.preferences?.countryCountingSystem,
      CountryCountingSystem.un197,
    );

    expect(cubit.state.preferences?.distanceUnit, DistanceUnit.km);
  });
}
