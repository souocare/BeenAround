import 'package:beenaround/features/legal/presentation/widgets/legal_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/login_cubit.dart';
import '../../application/login_state.dart';
import '../../data/login_repository.dart';
import '../widgets/auth_feedback_banner.dart';
import '../widgets/auth_form_field.dart';
import '../widgets/auth_instance_header.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/auth_submit_button.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    required this.onAuthenticated,
    this.instanceName = 'BeenAround',
    this.instanceDescription,
    this.initialLogin,
    this.successMessage,
    this.onCreateAccount,
    super.key,
  });

  final ValueChanged<LoginResult> onAuthenticated;

  final String instanceName;
  final String? instanceDescription;

  final String? initialLogin;
  final String? successMessage;

  /// Available only when public registration is enabled.
  final VoidCallback? onCreateAccount;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _loginController;

  final _passwordController = TextEditingController();

  bool _showPassword = false;

  @override
  void initState() {
    super.initState();

    _loginController = TextEditingController(text: widget.initialLogin ?? '');
  }

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();

    super.dispose();
  }

  void _submit() {
    final cubit = context.read<LoginCubit>();

    if (cubit.state.isSubmitting || cubit.state.phase == LoginPhase.success) {
      return;
    }

    if (_formKey.currentState?.validate() != true) {
      return;
    }

    FocusScope.of(context).unfocus();

    cubit.submit(
      login: _loginController.text,
      password: _passwordController.text,
    );
  }

  void _createAccount() {
    final state = context.read<LoginCubit>().state;

    if (state.isSubmitting || state.phase == LoginPhase.success) {
      return;
    }

    FocusScope.of(context).unfocus();

    widget.onCreateAccount?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BlocConsumer<LoginCubit, LoginState>(
      listenWhen: (previous, current) =>
          previous.phase != current.phase &&
          current.phase == LoginPhase.success,
      listener: (context, state) {
        final result = state.result;

        if (result != null) {
          widget.onAuthenticated(result);
        }
      },
      builder: (context, state) {
        final isBusy = state.isSubmitting || state.phase == LoginPhase.success;

        final successMessage = widget.successMessage;

        return AuthPageLayout(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AuthInstanceHeader(
                  instanceName: widget.instanceName,
                  instanceDescription: widget.instanceDescription,
                ),

                const SizedBox(height: 36),

                Text(
                  'Welcome back',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineLarge?.copyWith(
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 10),

                Text(
                  'Sign in to continue your travel story.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),

                if (successMessage != null &&
                    state.phase == LoginPhase.idle) ...[
                  const SizedBox(height: 24),

                  AuthFeedbackBanner(
                    message: successMessage,
                    type: AuthFeedbackType.success,
                  ),
                ],

                const SizedBox(height: 40),

                AuthFormField(
                  fieldKey: const Key('login_identifier'),
                  label: 'Username or email',
                  controller: _loginController,
                  icon: Icons.person_outline,
                  hintText: 'Username or email',
                  enabled: !isBusy,
                  validator: (value) {
                    final login = value?.trim() ?? '';

                    if (login.isEmpty) {
                      return 'Enter your username or email.';
                    }

                    if (login.length > 320) {
                      return 'Maximum 320 characters.';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 22),

                AuthFormField(
                  fieldKey: const Key('login_password'),
                  label: 'Password',
                  controller: _passwordController,
                  icon: Icons.lock_outline,
                  hintText: 'Password',
                  enabled: !isBusy,
                  obscureText: !_showPassword,
                  keyboardType: TextInputType.visiblePassword,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: isBusy ? null : (_) => _submit(),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Enter your password.';
                    }

                    if (value.length > 1024) {
                      return 'Maximum 1024 characters.';
                    }

                    return null;
                  },
                  suffix: IconButton(
                    tooltip: 'Toggle password visibility',
                    onPressed: isBusy
                        ? null
                        : () {
                            setState(() {
                              _showPassword = !_showPassword;
                            });
                          },
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),

                if (state.phase == LoginPhase.failure) ...[
                  const SizedBox(height: 22),

                  AuthFeedbackBanner(message: _failureMessage(state.failure)),
                ],

                const SizedBox(height: AppSpacing.xxl),

                AuthSubmitButton(
                  key: const Key('login_submit'),
                  label: 'Sign In',
                  loadingLabel: 'Signing in',
                  isSubmitting: isBusy,
                  onPressed: isBusy ? null : _submit,
                ),

                if (widget.onCreateAccount != null) ...[
                  const SizedBox(height: 22),

                  Text(
                    'New to this server?',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),

                  TextButton(
                    key: const Key('login_create_account'),
                    onPressed: isBusy ? null : _createAccount,
                    child: const Text('Create Account'),
                  ),
                ],

                const SizedBox(height: 30),

                Text(
                  'Your journeys. Your memories. Your space.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),

                if (widget.instanceName != 'BeenAround') ...[
                  const SizedBox(height: 8),

                  Text(
                    'Powered by BeenAround',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),

                LegalLinks(enabled: !isBusy),
              ],
            ),
          ),
        );
      },
    );
  }

  String _failureMessage(LoginFailure? failure) {
    return switch (failure) {
      LoginFailure.invalidCredentials => 'Invalid username/email or password.',

      LoginFailure.unavailable =>
        'Unable to connect to the server. Please try again.',

      LoginFailure.unexpected ||
      null => 'Something went wrong. Please try again.',
    };
  }
}
