import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/auth_cubit.dart';
import '../../application/login_cubit.dart';
import '../../application/login_state.dart';
import '../../application/public_instance_cubit.dart';
import '../../application/public_instance_state.dart';
import '../../application/registration_cubit.dart';
import '../../data/login_repository.dart';
import '../../data/public_instance_repository.dart';
import '../../data/registration_repository.dart';
import '../../domain/registration_result.dart';
import '../pages/login_page.dart';
import '../pages/registration_page.dart';

/// Coordinates account screens within an unauthenticated session.
///
/// The flow owns the public instance state. Each account form owns
/// its own application state through a dedicated BlocProvider.
class UnauthenticatedFlow extends StatefulWidget {
  const UnauthenticatedFlow({
    required this.authCubit,
    required this.loginRepository,
    required this.publicInstanceRepository,
    required this.registrationRepository,
    super.key,
  });

  final AuthCubit authCubit;

  final LoginRepository loginRepository;
  final PublicInstanceRepository publicInstanceRepository;
  final RegistrationRepository registrationRepository;

  @override
  State<UnauthenticatedFlow> createState() => _UnauthenticatedFlowState();
}

class _UnauthenticatedFlowState extends State<UnauthenticatedFlow> {
  late final PublicInstanceCubit _publicInstanceCubit;

  bool _showRegistration = false;

  String? _registeredUsername;

  @override
  void initState() {
    super.initState();

    _publicInstanceCubit = PublicInstanceCubit(
      repository: widget.publicInstanceRepository,
    );

    unawaited(_publicInstanceCubit.load());
  }

  @override
  void dispose() {
    unawaited(_publicInstanceCubit.close());

    super.dispose();
  }

  void _openRegistration(LoginCubit loginCubit) {
    if (!mounted ||
        _showRegistration ||
        loginCubit.isClosed ||
        loginCubit.state.isSubmitting ||
        loginCubit.state.phase == LoginPhase.success ||
        !_publicInstanceCubit.state.registrationEnabled) {
      return;
    }

    setState(() {
      _registeredUsername = null;
      _showRegistration = true;
    });
  }

  void _returnToLogin({String? registeredUsername}) {
    if (!mounted || !_showRegistration) {
      return;
    }

    setState(() {
      _registeredUsername = registeredUsername;
      _showRegistration = false;
    });

    unawaited(_publicInstanceCubit.refresh());
  }

  void _onRegistered(RegistrationResult result) {
    _returnToLogin(registeredUsername: result.username);
  }

  void _onRegistrationDisabled() {
    if (!mounted || !_showRegistration) {
      return;
    }

    _publicInstanceCubit.invalidateRegistrationAvailability();

    unawaited(_publicInstanceCubit.refresh());
  }

  Future<void> _acceptLogin(LoginCubit loginCubit, LoginResult result) async {
    if (!mounted ||
        _showRegistration ||
        loginCubit.isClosed ||
        widget.authCubit.isClosed ||
        widget.authCubit.state.isAuthenticated) {
      return;
    }

    try {
      await widget.authCubit.acceptLogin(result);
    } catch (_) {
      if (!mounted || loginCubit.isClosed) {
        return;
      }

      loginCubit.sessionPersistenceFailed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _publicInstanceCubit,
      child: BlocBuilder<PublicInstanceCubit, PublicInstanceState>(
        builder: (context, state) {
          if (_showRegistration) {
            return BlocProvider<RegistrationCubit>(
              key: const ValueKey('registration-flow'),
              create: (_) =>
                  RegistrationCubit(repository: widget.registrationRepository),
              child: RegistrationPage(
                instanceName: state.instanceName,
                instanceDescription: state.instanceDescription,
                onRegistered: _onRegistered,
                onBackToLogin: () => _returnToLogin(),
                onRegistrationDisabled: _onRegistrationDisabled,
              ),
            );
          }

          return BlocProvider<LoginCubit>(
            key: const ValueKey('login-flow'),
            create: (_) => LoginCubit(repository: widget.loginRepository),
            child: Builder(
              builder: (context) {
                final loginCubit = context.read<LoginCubit>();

                return LoginPage(
                  instanceName: state.instanceName,
                  instanceDescription: state.instanceDescription,
                  initialLogin: _registeredUsername,
                  successMessage: _registeredUsername != null
                      ? 'Your account has been created. '
                            'You can now sign in.'
                      : null,
                  onAuthenticated: (result) {
                    unawaited(_acceptLogin(loginCubit, result));
                  },
                  onCreateAccount: state.registrationEnabled
                      ? () => _openRegistration(loginCubit)
                      : null,
                );
              },
            ),
          );
        },
      ),
    );
  }
}
