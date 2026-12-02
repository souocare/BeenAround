import 'dart:async';

import 'package:beenaround/app/widgets/app_error_state.dart';
import 'package:beenaround/app/widgets/app_loading_state.dart';
import 'package:beenaround/features/account/data/api_personal_export_repository.dart';
import 'package:beenaround/features/account/domain/personal_export_repository.dart';
import 'package:beenaround/features/administration/data/api_administration_repository.dart';
import 'package:beenaround/features/administration/domain/admin_user_actions_repository.dart';
import 'package:beenaround/features/administration/domain/administration_repository.dart';
import 'package:beenaround/features/administration/domain/user_management_repository.dart';
import 'package:beenaround/features/auth/domain/authenticated_user.dart';
import 'package:beenaround/features/preferences/domain/preferences_repository.dart';
import 'package:beenaround/features/sessions/data/api_sessions_repository.dart';
import 'package:beenaround/features/sessions/domain/sessions_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/server_config.dart';
import '../../../core/network/api_client.dart';
import '../application/auth_cubit.dart';
import '../application/auth_state.dart';
import '../data/public_instance_repository.dart';
import '../data/registration_repository.dart';
import 'widgets/unauthenticated_flow.dart';
import '../data/login_repository.dart';
import '../data/secure_token_storage.dart';
import '../data/session_repository.dart';
import '../../../app/shell/authenticated_app_shell.dart';
import '../../explore/application/explore_cubit.dart';
import '../../explore/data/countries_repository.dart';
import '../../geography/data/city_repository_factory.dart';
import '../../geography/data/city_repository_handle.dart';
import '../../geography/domain/city_repository.dart';
import '../../geography/data/city_repository_factory.dart';
import '../../geography/data/lazy_city_repository.dart';
import '../../geography/domain/city_repository.dart';
import '../../geography/data/remote/api_city_visits_repository.dart';
import '../../geography/domain/city_visits_repository.dart';
import '../../residences/domain/residence_repository.dart';
import '../../residences/data/remote/api_residence_repository.dart';
import '../../wishlist/domain/wishlist_repository.dart';
import '../../wishlist/data/remote/api_wishlist_repository.dart';
import '../../trips/domain/trip_repository.dart';
import '../../trips/data/remote/api_trip_repository.dart';
import '../../trips/domain/trip_association_repository.dart';
import '../../trips/data/remote/api_trip_association_repository.dart';
import '../../flights/domain/flight_repository.dart';
import '../../flights/domain/airport_repository.dart';
import '../../flights/domain/airline_repository.dart';

import '../../flights/data/remote/api_flight_repository.dart';
import '../../flights/data/remote/api_airport_repository.dart';
import '../../flights/data/remote/api_airline_repository.dart';

import '../../statistics/data/api_statistics_repository.dart';
import '../../statistics/domain/statistics_repository.dart';
import '../../account/data/api_account_repository.dart';
import '../../account/domain/account_repository.dart';
import '../../preferences/application/preferences_cubit.dart';
import '../../preferences/data/api_preferences_repository.dart';
import '../../../app/theme/theme_cubit.dart';
import '../../preferences/application/preferences_state.dart';
import '../../preferences/presentation/appearance_theme_mapper.dart';
import '../../../app/theme/theme_cubit.dart';
import '../../preferences/application/preferences_state.dart';
import '../../preferences/presentation/appearance_theme_mapper.dart';
import '../../preferences/data/api_continent_assignments_repository.dart';
import '../../preferences/domain/continent_assignments_repository.dart';
import 'package:beenaround/features/administration/domain/instance_settings_repository.dart';
import '../../account/data/api_personal_import_repository.dart';
import '../../account/data/device_personal_import_file_picker.dart';
import '../../account/domain/personal_import_repository.dart';
import '../../account/domain/personal_import_file_picker.dart';

class AuthenticationDependencies {
  const AuthenticationDependencies({
    required this.loginRepository,
    required this.sessionRepository,
    required this.tokenStorage,
    this.preferencesRepository,
    this.publicInstanceRepository,
    this.registrationRepository,
  });

  final LoginRepository loginRepository;
  final SessionRepository sessionRepository;
  final SecureTokenStorage? tokenStorage;

  /// Optional overrides used by controlled application environments.
  final PreferencesRepository? preferencesRepository;
  final PublicInstanceRepository? publicInstanceRepository;
  final RegistrationRepository? registrationRepository;
}

typedef AuthenticationDependenciesFactory =
    AuthenticationDependencies Function(
      ApiClient apiClient,
      ServerConfig serverConfig,
      bool isWeb,
    );

class AuthenticationGateway extends StatefulWidget {
  const AuthenticationGateway({
    required this.serverConfig,
    required this.isWeb,
    this.dependenciesFactory,
    super.key,
  });

  final ServerConfig serverConfig;
  final bool isWeb;
  final AuthenticationDependenciesFactory? dependenciesFactory;

  @override
  State<AuthenticationGateway> createState() => _AuthenticationGatewayState();
}

class _AuthenticationGatewayState extends State<AuthenticationGateway> {
  late final ApiClient _apiClient;
  late final AuthCubit _authCubit;
  late final AuthenticationDependencies _dependencies;

  late final PublicInstanceRepository _publicInstanceRepository;
  late final RegistrationRepository _registrationRepository;

  @override
  void initState() {
    super.initState();

    _apiClient = ApiClient(serverConfig: widget.serverConfig);

    _dependencies =
        widget.dependenciesFactory?.call(
          _apiClient,
          widget.serverConfig,
          widget.isWeb,
        ) ??
        AuthenticationDependencies(
          loginRepository: ApiLoginRepository(
            apiClient: _apiClient,
            isWeb: widget.isWeb,
          ),
          sessionRepository: ApiSessionRepository(
            apiClient: _apiClient,
            isWeb: widget.isWeb,
          ),
          tokenStorage: widget.isWeb
              ? null
              : FlutterSecureTokenStorage(
                  serverOrigin: widget.serverConfig.baseUrl,
                ),
        );

    _publicInstanceRepository =
        _dependencies.publicInstanceRepository ??
        ApiPublicInstanceRepository(apiClient: _apiClient);

    _registrationRepository =
        _dependencies.registrationRepository ??
        ApiRegistrationRepository(apiClient: _apiClient);

    _authCubit = AuthCubit(
      sessionRepository: _dependencies.sessionRepository,
      tokenStorage: _dependencies.tokenStorage,
      isWeb: widget.isWeb,
    );

    _apiClient.configureAuthentication(
      authCubit: _authCubit,
      isWeb: widget.isWeb,
    );

    unawaited(_authCubit.restoreSession());
  }

  @override
  void dispose() {
    unawaited(_authCubit.close());

    _apiClient.dio.close(force: true);

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _authCubit,
      child: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          switch (state.phase) {
            case AuthPhase.initial:
            case AuthPhase.restoring:
              return const _AuthenticationLoadingPage();

            case AuthPhase.unauthenticated:
              return UnauthenticatedFlow(
                authCubit: _authCubit,
                loginRepository: _dependencies.loginRepository,
                publicInstanceRepository: _publicInstanceRepository,
                registrationRepository: _registrationRepository,
              );

            case AuthPhase.authenticated:
              final user = state.user;

              if (user == null) {
                return const _AuthenticationLoadingPage();
              }

              return _AuthenticatedSession(
                key: ValueKey((user.id, _authCubit.sessionGeneration)),
                apiClient: _apiClient,
                user: user,
                onLogout: _authCubit.logout,
                preferencesRepository: _dependencies.preferencesRepository,
                publicInstanceRepository: _publicInstanceRepository,
              );

            case AuthPhase.unavailable:
              return _AuthenticationUnavailablePage(
                onRetry: _authCubit.restoreSession,
              );
          }
        },
      ),
    );
  }
}

class _AuthenticationLoadingPage extends StatelessWidget {
  const _AuthenticationLoadingPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: AppLoadingState());
  }
}

class _AuthenticationUnavailablePage extends StatelessWidget {
  const _AuthenticationUnavailablePage({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppErrorState(
        title: 'Unable to restore your session.',
        message: 'Please try again to reconnect to your BeenAround server.',
        icon: Icons.cloud_off_outlined,
        onRetry: onRetry,
      ),
    );
  }
}

class _AuthenticatedSession extends StatefulWidget {
  const _AuthenticatedSession({
    required this.apiClient,
    required this.user,
    required this.onLogout,
    required this.publicInstanceRepository,
    this.preferencesRepository,
    super.key,
  });

  final ApiClient apiClient;
  final AuthenticatedUser user;
  final Future<void> Function() onLogout;
  final PublicInstanceRepository publicInstanceRepository;
  final PreferencesRepository? preferencesRepository;

  @override
  State<_AuthenticatedSession> createState() => _AuthenticatedSessionState();
}

class _AuthenticatedSessionState extends State<_AuthenticatedSession> {
  late final LazyCityRepository _cityRepository;

  final Object _themeOwner = Object();

  ThemeCubit? _themeCubit;

  @override
  void initState() {
    super.initState();

    _cityRepository = LazyCityRepository(
      createHandle: () => createCityRepository(apiClient: widget.apiClient),
    );
  }

  @override
  void dispose() {
    _themeCubit?.clearAuthenticatedTheme(owner: _themeOwner);

    unawaited(_cityRepository.close());

    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    _themeCubit ??= context.read<ThemeCubit>();
  }

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<PublicInstanceRepository>.value(
          value: widget.publicInstanceRepository,
        ),
        RepositoryProvider<CityRepository>.value(value: _cityRepository),
        RepositoryProvider<CityVisitsRepository>(
          create: (_) => ApiCityVisitsRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<CountriesRepository>(
          create: (_) => ApiCountriesRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<ResidenceRepository>(
          create: (_) => ApiResidenceRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<WishlistRepository>(
          create: (_) => ApiWishlistRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<TripRepository>(
          create: (_) => ApiTripRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<StatisticsRepository>(
          create: (_) => ApiStatisticsRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<AccountRepository>(
          create: (_) => ApiAccountRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<PersonalExportRepository>(
          create: (_) =>
              ApiPersonalExportRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<PersonalImportRepository>(
          create: (_) =>
              ApiPersonalImportRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<PersonalImportFilePicker>(
          create: (_) => const DevicePersonalImportFilePicker(),
        ),
        RepositoryProvider<SessionsRepository>(
          create: (_) => ApiSessionsRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<ContinentAssignmentsRepository>(
          create: (_) =>
              ApiContinentAssignmentsRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<ApiAdministrationRepository>(
          create: (_) =>
              ApiAdministrationRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<AdministrationRepository>(
          create: (context) => context.read<ApiAdministrationRepository>(),
        ),
        RepositoryProvider<UserManagementRepository>(
          create: (context) => context.read<ApiAdministrationRepository>(),
        ),
        RepositoryProvider<AdminUserActionsRepository>(
          create: (context) => context.read<ApiAdministrationRepository>(),
        ),
        RepositoryProvider<InstanceSettingsRepository>(
          create: (context) => context.read<ApiAdministrationRepository>(),
        ),
        RepositoryProvider<TripAssociationRepository>(
          create: (_) =>
              ApiTripAssociationRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<FlightRepository>(
          create: (_) => ApiFlightRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<AirportRepository>(
          create: (_) => ApiAirportRepository(apiClient: widget.apiClient),
        ),
        RepositoryProvider<AirlineRepository>(
          create: (_) => ApiAirlineRepository(apiClient: widget.apiClient),
        ),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider<PreferencesCubit>(
            lazy: false,
            create: (context) => PreferencesCubit(
              repository:
                  widget.preferencesRepository ??
                  ApiPreferencesRepository(apiClient: widget.apiClient),
              authCubit: context.read<AuthCubit>(),
            )..loadPreferences(),
          ),
          BlocProvider<ExploreCubit>(
            create: (context) =>
                ExploreCubit(repository: context.read<CountriesRepository>())
                  ..load(),
          ),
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
              owner: _themeOwner,
              mode: preferences.appearance.toThemeMode(),
            );
          },
          child: AuthenticatedAppShell(
            user: widget.user,
            onLogout: widget.onLogout,
          ),
        ),
      ),
    );
  }
}
