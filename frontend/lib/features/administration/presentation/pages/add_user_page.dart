import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../application/create_admin_user_cubit.dart';
import '../../application/create_admin_user_state.dart';
import '../../domain/admin_user_create_request.dart';

/// Form for creating a BeenAround account administratively.
///
/// Validation here improves usability. The backend remains authoritative
/// for identity uniqueness, password policy and authorization.
class AddUserPage extends StatefulWidget {
  const AddUserPage({super.key});

  @override
  State<AddUserPage> createState() => _AddUserPageState();
}

class _AddUserPageState extends State<AddUserPage> {
  final _formKey = GlobalKey<FormState>();

  final _usernameController = TextEditingController();
  final _emailController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isActive = true;
  bool _isAdmin = false;
  bool _passwordVisible = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _emailController.dispose();
    _displayNameController.dispose();
    _passwordController.dispose();

    super.dispose();
  }

  String? _validateUsername(String? value) {
    final username = value?.trim() ?? '';

    if (username.isEmpty) {
      return 'Username is required.';
    }

    if (username.length < 3 || username.length > 32) {
      return 'Username must contain 3–32 characters.';
    }

    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(username)) {
      return 'Use letters, numbers and underscores only.';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    final email = value?.trim() ?? '';

    if (email.isEmpty) return null;

    if (email.length > 320) {
      return 'Email is too long.';
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  String? _validateDisplayName(String? value) {
    final name = value?.trim() ?? '';

    if (name.length > 100) {
      return 'Display name must not exceed 100 characters.';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    final password = value ?? '';

    if (password.length < 12) {
      return 'Password must contain at least 12 characters.';
    }

    if (password.length > 1024) {
      return 'Password must not exceed 1024 characters.';
    }

    return null;
  }

  void _onFormChanged(String _) {
    context.read<CreateAdminUserCubit>().clearRecoverableError();
  }

  Future<void> _submit() async {
    final cubit = context.read<CreateAdminUserCubit>();

    if (!cubit.state.canSubmit) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final request = AdminUserCreateRequest(
      username: _usernameController.text,
      email: _emailController.text,
      displayName: _displayNameController.text,
      password: _passwordController.text,
      isActive: _isActive,
      isAdmin: _isAdmin,
    );

    final created = await cubit.createUser(request);

    if (!mounted || !created) return;

    final createdUser = cubit.state.createdUser;

    if (createdUser == null) return;

    _passwordController.clear();

    Navigator.of(context).pop(createdUser);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return BlocBuilder<CreateAdminUserCubit, CreateAdminUserState>(
      builder: (context, state) {
        final submitting = state.isSubmitting;
        final canEdit = !submitting && !state.isAccessDenied;

        return PopScope(
          canPop: !submitting,
          child: Scaffold(
            appBar: AppBar(title: const Text('Add User')),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    children: [
                      Text(
                        'CREATE ACCOUNT',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.1,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Add someone to BeenAround',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),

                      const SizedBox(height: 8),

                      Text(
                        'Create a new account for this instance.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),

                      const SizedBox(height: 28),

                      Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              key: const Key('add-user-username'),
                              controller: _usernameController,
                              enabled: canEdit,
                              onChanged: _onFormChanged,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              validator: _validateUsername,
                              decoration: const InputDecoration(
                                labelText: 'Username *',
                                hintText: 'johndoe',
                                border: OutlineInputBorder(),
                              ),
                            ),

                            const SizedBox(height: 18),

                            TextFormField(
                              key: const Key('add-user-email'),
                              controller: _emailController,
                              enabled: canEdit,
                              onChanged: _onFormChanged,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autocorrect: false,
                              validator: _validateEmail,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                                hintText: 'john@example.com',
                                border: OutlineInputBorder(),
                              ),
                            ),

                            const SizedBox(height: 18),

                            TextFormField(
                              key: const Key('add-user-display-name'),
                              controller: _displayNameController,
                              enabled: canEdit,
                              onChanged: _onFormChanged,
                              textInputAction: TextInputAction.next,
                              validator: _validateDisplayName,
                              decoration: const InputDecoration(
                                labelText: 'Display Name',
                                hintText: 'John Doe',
                                border: OutlineInputBorder(),
                              ),
                            ),

                            const SizedBox(height: 18),

                            TextFormField(
                              key: const Key('add-user-password'),
                              controller: _passwordController,
                              enabled: canEdit,
                              onChanged: _onFormChanged,
                              obscureText: !_passwordVisible,
                              enableSuggestions: false,
                              autocorrect: false,
                              validator: _validatePassword,
                              decoration: InputDecoration(
                                labelText: 'Password *',
                                helperText: 'Minimum 12 characters',
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  tooltip: _passwordVisible
                                      ? 'Hide password'
                                      : 'Show password',
                                  onPressed: canEdit
                                      ? () {
                                          setState(() {
                                            _passwordVisible =
                                                !_passwordVisible;
                                          });
                                        }
                                      : null,
                                  icon: Icon(
                                    _passwordVisible
                                        ? Icons.visibility_off_outlined
                                        : Icons.visibility_outlined,
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 30),

                            Text(
                              'ACCOUNT SETTINGS',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.1,
                              ),
                            ),

                            const SizedBox(height: 12),

                            Card(
                              child: Column(
                                children: [
                                  SwitchListTile(
                                    key: const Key('add-user-active'),
                                    title: const Text('Active Account'),
                                    subtitle: const Text(
                                      'Allow this user to sign in.',
                                    ),
                                    value: _isActive,
                                    onChanged: canEdit
                                        ? (value) {
                                            setState(() {
                                              _isActive = value;
                                            });

                                            context
                                                .read<CreateAdminUserCubit>()
                                                .clearRecoverableError();
                                          }
                                        : null,
                                  ),

                                  const Divider(height: 1),

                                  SwitchListTile(
                                    key: const Key('add-user-admin'),
                                    title: const Text('Administrator'),
                                    subtitle: const Text(
                                      'Allow this user to manage the instance.',
                                    ),
                                    value: _isAdmin,
                                    onChanged: canEdit
                                        ? (value) {
                                            setState(() {
                                              _isAdmin = value;
                                            });

                                            context
                                                .read<CreateAdminUserCubit>()
                                                .clearRecoverableError();
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 24),

                            if (state.phase == CreateAdminUserPhase.conflict)
                              const _FormMessage(
                                icon: Icons.error_outline,
                                message: 'Username or email is already in use.',
                              ),

                            if (state.phase == CreateAdminUserPhase.validation)
                              const _FormMessage(
                                icon: Icons.error_outline,
                                message:
                                    'Please review the account information.',
                              ),

                            if (state.phase == CreateAdminUserPhase.failure)
                              const _FormMessage(
                                icon: Icons.error_outline,
                                message:
                                    'Unable to create the account. '
                                    'Check the connection and verify '
                                    'whether the account already exists '
                                    'before trying again.',
                              ),

                            if (state.isAccessDenied)
                              const _FormMessage(
                                icon: Icons.lock_outline,
                                message:
                                    'Your session is no longer authorized '
                                    'to create user accounts.',
                              ),

                            if (state.phase == CreateAdminUserPhase.conflict ||
                                state.phase ==
                                    CreateAdminUserPhase.validation ||
                                state.phase == CreateAdminUserPhase.failure ||
                                state.isAccessDenied)
                              const SizedBox(height: 18),

                            FilledButton(
                              key: const Key('add-user-submit'),
                              onPressed: state.canSubmit ? _submit : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                child: submitting
                                    ? const SizedBox(
                                        height: 20,
                                        width: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Create User'),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FormMessage extends StatelessWidget {
  const _FormMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.onErrorContainer),

          const SizedBox(width: 12),

          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
