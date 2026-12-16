import 'package:flutter/material.dart';

import '../../../model/role_permission/role_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/filter_dropdown_widget.dart';
import '../../../widgets/input_form_fields.dart';

/// "Create User" on the Role List page: an administrator enters the user's
/// name, email, a password and picks a role. backend2 (POST /users) creates
/// the account unverified and emails the user a verification link; they sign
/// in with this password once the link is opened.
///
/// Resolves to true when a user was created.
Future<bool?> showCreateUserDialog(
  BuildContext context, {
  required FetchApi api,
  required List<Role> roles,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CreateUserDialog(api: api, roles: roles),
  );
}

class _CreateUserDialog extends StatefulWidget {
  final FetchApi api;
  final List<Role> roles;

  const _CreateUserDialog({required this.api, required this.roles});

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  static const _minPasswordLength = 6;
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _role;
  bool _showPassword = false;
  bool _saving = false;

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _roleError;
  String? _submitError;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool _validate() {
    final name = _name.text.trim();
    final email = _email.text.trim();
    final password = _password.text;
    setState(() {
      _nameError = name.isEmpty ? 'Name is required' : null;
      _emailError = email.isEmpty
          ? 'Email is required'
          : !_emailPattern.hasMatch(email)
          ? 'Enter a valid email address'
          : null;
      _passwordError = password.length < _minPasswordLength
          ? 'Password must be at least $_minPasswordLength characters'
          : null;
      _roleError = _role == null ? 'Select a role' : null;
      _submitError = null;
    });
    return _nameError == null &&
        _emailError == null &&
        _passwordError == null &&
        _roleError == null;
  }

  Future<void> _submit() async {
    if (_saving || !_validate()) return;
    setState(() => _saving = true);
    try {
      await widget.api.createUser(
        name: _name.text.trim(),
        email: _email.text.trim().toLowerCase(),
        password: _password.text,
        role: _role!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        final message = error is BuyerApiException
            ? error.message
            : error.toString();
        if (error is BuyerApiException && error.statusCode == 409) {
          _emailError = message;
        } else {
          _submitError = message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Create User',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'The user gets a verification email and can sign in with '
                'this password once they verify.',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 20),
              LabeledTextField(
                label: 'Name',
                hintText: 'Enter full name',
                controller: _name,
                isRequired: true,
                height: 44,
                errorText: _nameError,
              ),
              const SizedBox(height: 14),
              LabeledTextField(
                label: 'Email',
                hintText: 'name@company.com',
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                isRequired: true,
                height: 44,
                errorText: _emailError,
              ),
              const SizedBox(height: 14),
              LabeledTextField(
                label: 'Password',
                hintText: 'At least $_minPasswordLength characters',
                controller: _password,
                obscureText: !_showPassword,
                isRequired: true,
                height: 44,
                errorText: _passwordError,
                suffix: InkWell(
                  onTap: () => setState(() => _showPassword = !_showPassword),
                  child: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _roleDropdown(),
              if (_submitError != null) ...[
                const SizedBox(height: 14),
                Text(
                  _submitError!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  SecondaryButton(
                    label: 'Cancel',
                    outlined: true,
                    width: 120,
                    height: 40,
                    fontSize: 14,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 12),
                  PrimaryButton(
                    label: _saving ? 'Creating...' : 'Create User',
                    width: 120,
                    height: 40,
                    fontSize: 14,
                    borderRadius: 6,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    onPressed: _saving ? null : _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _roleDropdown() {
    final names = widget.roles
        .map((r) => r.name)
        .where((n) => n.isNotEmpty)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            text: 'Role',
            children: const [
              TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
          style: AppTextStyles.fieldLabel,
        ),
        const SizedBox(height: 8),
        // The searchable dropdown the order forms use (Buyer Name): a
        // search box above a short, scrolling list of roles.
        IgnorePointer(
          ignoring: _saving,
          child: FilterDropdownWidget(
            label:
                _role ?? (names.isEmpty ? 'No roles available' : 'Select role'),
            selectableLabel: true,
            options: names,
            onSelected: (value) => setState(() {
              _role = value;
              _roleError = null;
            }),
            width: double.infinity,
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            backgroundColor: AppColors.dropdownBg,
            borderColor: _roleError != null
                ? Colors.red
                : AppColors.dropdownBorder,
            labelStyle: _role == null
                ? AppTextStyles.dropdownLabel.copyWith(
                    color: AppColors.textSecondary,
                  )
                : AppTextStyles.dropdownLabel.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
            searchable: true,
            fitMenuToOptions: true,
          ),
        ),
        if (_roleError != null) ...[
          const SizedBox(height: 4),
          Text(
            _roleError!,
            style: const TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }
}
