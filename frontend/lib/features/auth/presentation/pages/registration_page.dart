import 'package:beenaround/features/legal/presentation/widgets/legal_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme/app_tokens.dart';
import '../../application/registration_cubit.dart';
import '../../application/registration_state.dart';
import '../../data/registration_repository.dart';
import '../../domain/registration_result.dart';
import '../../domain/registration_validator.dart';
import '../widgets/auth_feedback_banner.dart';
import '../widgets/auth_form_field.dart';
import '../widgets/auth_instance_header.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/auth_submit_button.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({
    required this.onRegistered,
    required this.onBackToLogin,
    required this.onRegistrationDisabled,
    this.instanceName = 'BeenAround',
    this.instanceDescription,
    super.key,
  });

  final ValueChanged<RegistrationResult> onRegistered;
  final VoidCallback onBackToLogin;
  final VoidCallback onRegistrationDisabled;

  final String instanceName;
  final String? instanceDescription;

  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  final _formKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _hasAttemptedSubmission = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();

    super.dispose();
  }

  void _submit() {
    final cubit = context.read<RegistrationCubit>();

    if (!cubit.state.canSubmit) {
      return;
    }

    if (!_hasAttemptedSubmission) {
      setState(() {
        _hasAttemptedSubmission = true;
      });
    }

    if (_formKey.currentState?.validate() != true) {
      return;
    }

    FocusScope.of(context).unfocus();

    cubit.submit(
      username: _usernameController.text,
      displayName: _displayNameController.text,
      email: _emailController.text,
      password: _passwordController.text,
      confirmPassword: _confirmPasswordController.text,
    );
  }

  void _backToLogin() {
    final state = context.read<RegistrationCubit>().state;

    if (state.isSubmitting || state.isSuccess) {
      return;
    }

    FocusScope.of(context).unfocus();

    TextInput.finishAutofillContext(shouldSave: false);

    widget.onBackToLogin();
  }

  void _handleState(BuildContext context, RegistrationState state) {
    final result = state.result;

    if (state.isSuccess && result != null) {
      FocusScope.of(context).unfocus();

      TextInput.finishAutofillContext(shouldSave: true);

      _passwordController.clear();
      _confirmPasswordController.clear();

      widget.onRegistered(result);

      return;
    }

    if (state.isRegistrationDisabled) {
      widget.onRegistrationDisabled();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RegistrationCubit, RegistrationState>(
      listenWhen: (previous, current) =>
          (!previous.isSuccess && current.isSuccess) ||
          (!previous.isRegistrationDisabled && current.isRegistrationDisabled),
      listener: _handleState,
      builder: (context, state) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        final canEdit = state.canSubmit;

        final canGoBack = !state.isSubmitting && !state.isSuccess;

        return PopScope<Object?>(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop && canGoBack) {
              _backToLogin();
            }
          },
          child: AuthPageLayout(
            child: AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: Form(
                key: _formKey,
                autovalidateMode: _hasAttemptedSubmission
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuthInstanceHeader(
                      instanceName: widget.instanceName,
                      instanceDescription: widget.instanceDescription,
                    ),

                    const SizedBox(height: 36),

                    Text(
                      'Create an account',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontSize: 30,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 10),

                    Text(
                      'Start recording your journeys and exploring your world.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 36),

                    AuthFormField(
                      fieldKey: const Key('registration_username'),
                      label: 'Username',
                      controller: _usernameController,
                      icon: Icons.person_outline,
                      hintText: 'Choose a username',
                      autofillHints: const [AutofillHints.newUsername],
                      enabled: canEdit,
                      validator: RegistrationValidator.validateUsername,
                    ),

                    const SizedBox(height: 18),

                    AuthFormField(
                      fieldKey: const Key('registration_display_name'),
                      label: 'Display name (optional)',
                      controller: _displayNameController,
                      icon: Icons.badge_outlined,
                      hintText: 'Your name',
                      textCapitalization: TextCapitalization.words,
                      autofillHints: const [AutofillHints.name],
                      enabled: canEdit,
                      enableSuggestions: true,
                      validator: RegistrationValidator.validateDisplayName,
                    ),

                    const SizedBox(height: 18),

                    AuthFormField(
                      fieldKey: const Key('registration_email'),
                      label: 'Email (optional)',
                      controller: _emailController,
                      icon: Icons.mail_outline,
                      hintText: 'Your email address',
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      enabled: canEdit,
                      validator: RegistrationValidator.validateEmail,
                    ),

                    const SizedBox(height: 18),

                    AuthFormField(
                      fieldKey: const Key('registration_password'),
                      label: 'Password',
                      controller: _passwordController,
                      icon: Icons.lock_outline,
                      hintText: 'Choose a password',
                      helperText:
                          'Use at least '
                          '${RegistrationValidator.passwordMinLength} '
                          'characters.',
                      keyboardType: TextInputType.visiblePassword,
                      autofillHints: const [AutofillHints.newPassword],
                      enabled: canEdit,
                      obscureText: !_showPassword,
                      validator: RegistrationValidator.validatePassword,
                      suffix: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        onPressed: canEdit
                            ? () {
                                setState(() {
                                  _showPassword = !_showPassword;
                                });
                              }
                            : null,
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),

                    const SizedBox(height: 18),

                    AuthFormField(
                      fieldKey: const Key('registration_confirm_password'),
                      label: 'Confirm password',
                      controller: _confirmPasswordController,
                      icon: Icons.lock_reset_outlined,
                      hintText: 'Repeat your password',
                      keyboardType: TextInputType.visiblePassword,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                      enabled: canEdit,
                      obscureText: !_showConfirmPassword,
                      validator: (value) {
                        return RegistrationValidator.validatePasswordConfirmation(
                          value,
                          password: _passwordController.text,
                        );
                      },
                      onFieldSubmitted: canEdit ? (_) => _submit() : null,
                      suffix: IconButton(
                        tooltip: _showConfirmPassword
                            ? 'Hide password confirmation'
                            : 'Show password confirmation',
                        onPressed: canEdit
                            ? () {
                                setState(() {
                                  _showConfirmPassword = !_showConfirmPassword;
                                });
                              }
                            : null,
                        icon: Icon(
                          _showConfirmPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),

                    if (state.hasFailure) ...[
                      const SizedBox(height: 22),

                      AuthFeedbackBanner(
                        message: _failureMessage(state.failure),
                      ),
                    ],

                    const SizedBox(height: 30),

                    AuthSubmitButton(
                      key: const Key('registration_submit'),
                      label: 'Create Account',
                      loadingLabel: 'Creating account',
                      isSubmitting: state.isSubmitting,
                      onPressed: state.canSubmit ? _submit : null,
                    ),

                    const SizedBox(height: AppSpacing.sm),

                    LegalLinks(enabled: canGoBack),

                    const SizedBox(height: 22),

                    Text(
                      'Already have an account?',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),

                    TextButton(
                      key: const Key('registration_back_to_login'),
                      onPressed: canGoBack ? _backToLogin : null,
                      child: const Text('Sign In'),
                    ),

                    const SizedBox(height: 26),

                    Text(
                      'Powered by BeenAround',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _failureMessage(RegistrationFailure? failure) {
    return switch (failure) {
      RegistrationFailure.registrationDisabled =>
        'Account registration is no longer available on this server. '
            'Please return to sign in.',

      RegistrationFailure.identityConflict =>
        'This username or email address is already in use.',

      RegistrationFailure.validation =>
        'Please review the information entered.',

      RegistrationFailure.unavailable =>
        'Unable to confirm account creation. '
            'Try signing in before submitting again.',

      RegistrationFailure.unexpected || null =>
        'Something went wrong while confirming account creation. '
            'Try signing in before submitting again.',
    };
  }
}
