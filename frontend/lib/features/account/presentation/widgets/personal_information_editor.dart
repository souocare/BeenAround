import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/account_cubit.dart';
import '../../application/account_state.dart';
import '../../domain/account.dart';
import '../../domain/account_repository.dart';
import '../../domain/account_update.dart';

class PersonalInformationEditor extends StatefulWidget {
  const PersonalInformationEditor({
    required this.account,
    required this.onCancel,
    required this.onSaved,
    super.key,
  });

  final Account account;
  final VoidCallback onCancel;
  final VoidCallback onSaved;

  @override
  State<PersonalInformationEditor> createState() =>
      _PersonalInformationEditorState();
}

class _PersonalInformationEditorState extends State<PersonalInformationEditor> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _usernameController;
  late final TextEditingController _displayNameController;
  late final TextEditingController _emailController;
  String? _submittedUsername;
  String? _submittedEmail;

  @override
  void initState() {
    super.initState();

    _usernameController = TextEditingController(text: widget.account.username);

    _displayNameController = TextEditingController(
      text: widget.account.displayName ?? '',
    );

    _emailController = TextEditingController(text: widget.account.email ?? '');

    _usernameController.addListener(_onFieldChanged);
    _displayNameController.addListener(_onFieldChanged);
    _emailController.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    _emailController.dispose();

    super.dispose();
  }

  void _onFieldChanged() {
    if (!mounted) return;

    setState(() {});
  }

  String get _username => _usernameController.text.trim();

  String get _displayName => _displayNameController.text.trim();

  String get _email => _emailController.text.trim();

  String get _originalDisplayName => widget.account.displayName ?? '';

  String get _originalEmail => widget.account.email ?? '';

  bool get _hasChanges {
    return _username != widget.account.username ||
        _displayName != _originalDisplayName ||
        _email != _originalEmail;
  }

  bool _hasUsernameConflict(AccountState state) {
    return state.hasError &&
        state.failure == AccountFailure.conflict &&
        state.conflictField == 'username' &&
        _submittedUsername == _username;
  }

  bool _hasEmailConflict(AccountState state) {
    return state.hasError &&
        state.failure == AccountFailure.conflict &&
        state.conflictField == 'email' &&
        _submittedEmail == _email;
  }

  bool _hasVisibleFailure(AccountState state) {
    if (!state.hasError) return false;

    if (state.failure != AccountFailure.conflict) {
      return true;
    }

    return switch (state.conflictField) {
      'username' => _hasUsernameConflict(state),
      'email' => _hasEmailConflict(state),
      _ => true,
    };
  }

  AccountUpdate _buildUpdate() {
    final usernameUpdate = _username != widget.account.username
        ? AccountFieldUpdate<String>.set(_username)
        : const AccountFieldUpdate<String>.unchanged();

    final displayNameUpdate = _displayName == _originalDisplayName
        ? const AccountFieldUpdate<String>.unchanged()
        : _displayName.isEmpty
        ? const AccountFieldUpdate<String>.clear()
        : AccountFieldUpdate<String>.set(_displayName);

    final emailUpdate = _email == _originalEmail
        ? const AccountFieldUpdate<String>.unchanged()
        : _email.isEmpty
        ? const AccountFieldUpdate<String>.clear()
        : AccountFieldUpdate<String>.set(_email);

    return AccountUpdate(
      username: usernameUpdate,
      displayName: displayNameUpdate,
      email: emailUpdate,
    );
  }

  Future<void> _save() async {
    if (!_hasChanges) return;

    final cubit = context.read<AccountCubit>();

    if (cubit.state.isSaving) return;

    if (!_formKey.currentState!.validate()) return;

    final update = _buildUpdate();

    // Associate any server-side conflict with the submitted values.
    _submittedUsername = _username;
    _submittedEmail = _email;

    await cubit.updateAccount(update);

    if (!mounted) return;

    final state = cubit.state;

    if (state.phase == AccountPhase.ready &&
        state.account?.id == widget.account.id) {
      widget.onSaved();
    }
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (username.isEmpty) {
      return 'Username is required.';
    }

    if (username.length < 3) {
      return 'Username must contain at least 3 characters.';
    }

    if (username.length > 32) {
      return 'Username cannot exceed 32 characters.';
    }

    return null;
  }

  String? _validateDisplayName(String? value) {
    final displayName = value?.trim() ?? '';

    if (displayName.length > 100) {
      return 'Display name cannot exceed 100 characters.';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) return null;

    if (email.length > 320) {
      return 'Email cannot exceed 320 characters.';
    }

    final atIndex = email.indexOf('@');

    if (atIndex <= 0 || atIndex == email.length - 1 || email.contains(' ')) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  String _failureMessage(AccountFailure? failure) {
    return switch (failure) {
      AccountFailure.conflict => 'This username or email is already in use.',
      AccountFailure.validation => 'Please review the information entered.',
      AccountFailure.unauthorized => 'Your session is no longer valid.',
      AccountFailure.unavailable =>
        'Unable to connect to the server. Please try again.',
      _ => 'Unable to save your changes. Please try again.',
    };
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? helper,
    String? error,
  }) {
    final colors = Theme.of(context).colorScheme;

    OutlineInputBorder border({Color? color, double width = 1}) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: color == null
            ? BorderSide.none
            : BorderSide(color: color, width: width),
      );
    }

    return InputDecoration(
      labelText: label,
      helperText: helper,
      errorText: error,
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.45),
      border: border(),
      enabledBorder: border(),
      focusedBorder: border(color: colors.primary, width: 1.5),
      errorBorder: border(color: colors.error),
      focusedErrorBorder: border(color: colors.error, width: 1.5),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return BlocBuilder<AccountCubit, AccountState>(
      builder: (context, state) {
        final isSaving = state.isSaving;

        return Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit information',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),

              const SizedBox(height: 8),

              Text(
                'Update the personal information associated '
                'with your BeenAround account.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: 28),

              TextFormField(
                controller: _usernameController,
                enabled: !isSaving,
                textInputAction: TextInputAction.next,
                maxLength: 32,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                decoration: _fieldDecoration(
                  label: 'Username',
                  error: _hasUsernameConflict(state)
                      ? 'This username is already in use.'
                      : null,
                ),
                validator: _validateUsername,
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _displayNameController,
                enabled: !isSaving,
                textInputAction: TextInputAction.next,
                maxLength: 100,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                decoration: _fieldDecoration(
                  label: 'Display Name',
                  helper: 'Optional',
                ),
                validator: _validateDisplayName,
              ),

              const SizedBox(height: 12),

              TextFormField(
                controller: _emailController,
                enabled: !isSaving,
                textInputAction: TextInputAction.done,
                keyboardType: TextInputType.emailAddress,
                maxLength: 320,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      maxLength,
                    }) => null,
                decoration: _fieldDecoration(
                  label: 'Email Address',
                  helper: 'Optional',
                  error: _hasEmailConflict(state)
                      ? 'This email address is already in use.'
                      : null,
                ),
                validator: _validateEmail,
              ),

              if (_hasVisibleFailure(state)) ...[
                const SizedBox(height: 12),

                Text(
                  _failureMessage(state.failure),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                  ),
                ),
              ],

              const SizedBox(height: 28),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isSaving ? null : widget.onCancel,
                      child: const Text('Cancel'),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: FilledButton(
                      onPressed: isSaving || !_hasChanges ? null : _save,
                      child: isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save Changes'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
