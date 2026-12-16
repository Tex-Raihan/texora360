import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;

import 'package:texora360/services/auth_api.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/widgets/input_form_fields.dart';

class SupplierSignupPage extends StatefulWidget {
  const SupplierSignupPage({super.key});

  @override
  State<SupplierSignupPage> createState() => _SupplierSignupPageState();
}

class _SupplierSignupPageState extends State<SupplierSignupPage> {
  static final _labelStyle = AppTextStyles.fieldLabel.copyWith(
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );
  static const _hintStyle = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF9F9F9F),
  );
  static const _dialingCodes = <String, String>{
    'BD': '+880',
    'US': '+1',
    'CA': '+1',
    'GB': '+44',
    'DE': '+49',
    'FR': '+33',
    'IN': '+91',
    'CN': '+86',
    'AU': '+61',
    'AE': '+971',
  };

  final _supplierNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  /// What the server rejected, by field: shown under that field until it is
  /// changed.
  Map<String, String> _serverErrors = {};

  String _country = 'BD';
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _acceptedTerms = false;
  bool _showValidation = false;

  String? _requiredError(TextEditingController controller) {
    if (!_showValidation || controller.text.trim().isNotEmpty) return null;
    return 'This field is required';
  }

  String? get _confirmPasswordError {
    if (!_showValidation) return null;
    if (_confirmPasswordController.text.isEmpty) {
      return 'This field is required';
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      return 'Passwords do not match';
    }
    return null;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  final _authApi = AuthApi();
  bool _isSubmitting = false;

  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _showValidation = true);

    if (!_acceptedTerms) {
      _toast('Please accept the Terms & Conditions and Privacy Policy');
      return;
    }

    if (_supplierNameController.text.trim().isEmpty ||
        _emailController.text.trim().isEmpty ||
        _phoneController.text.trim().isEmpty ||
        _passwordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      _toast('Please complete all required fields');
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      _toast('Passwords do not match');
      return;
    }

    final email = _emailController.text.trim();
    setState(() {
      _isSubmitting = true;
      _serverErrors = {};
    });
    try {
      await _authApi.supplierRegister(
        supplierName: _supplierNameController.text.trim(),
        email: email,
        phoneCountryCode: _country,
        phoneNumber: _phoneController.text.trim(),
        password: _passwordController.text,
        confirmPassword: _confirmPasswordController.text,
        acceptTerms: _acceptedTerms,
      );
      if (!mounted) return;
      context.go(
        Uri(
          path: SupplierPaths.verifyEmail,
          queryParameters: {'email': email},
        ).toString(),
      );
    } on AuthException catch (e) {
      if (mounted) {
        setState(() => _serverErrors = {...e.fieldErrors});
        // A 409 with fields is a taken name, email or phone number: shown
        // under its field only. Other errors keep the snack bar.
        if (!(e.statusCode == 409 && e.fieldErrors.isNotEmpty)) {
          _toast(e.message);
        }
      }
    } catch (e) {
      if (mounted) _toast('Could not create the account: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Widget _passwordVisibilityButton({
    required bool obscure,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Icon(
        obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 20,
        color: AppColors.textSecondary,
      ),
    );
  }

  Widget _buildPhoneField() {
    final errorText =
        _serverErrors['phoneNumber'] ?? _requiredError(_phoneController);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: _labelStyle,
            children: const [
              TextSpan(text: 'Phone Number'),
              TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 400;
            return Row(
              children: [
                Container(
                  width: 98,
                  height: 46,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0x1A000000)),
                  ),
                  child: PhoneCountryCodeField(
                    value: _country,
                    onChanged: (value) => setState(() {
                      _country = value;
                      _serverErrors.remove('phoneNumber');
                    }),
                    backgroundColor: const Color(0xFFF9FAFB),
                    horizontalPadding: 16,
                    showRightBorder: false,
                  ),
                ),
                SizedBox(width: compact ? 4 : 8),
                Expanded(
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: AppColors.tableHeaderBg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: errorText == null
                            ? AppColors.border
                            : Colors.red,
                      ),
                    ),
                    child: TextField(
                      controller: _phoneController,
                      onChanged: (_) => setState(
                        () => _serverErrors.remove('phoneNumber'),
                      ),
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9 _-]')),
                      ],
                      textAlignVertical: TextAlignVertical.center,
                      style: AppTextStyles.dropdownLabel.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText:
                            '${_dialingCodes[_country] ?? ''} 212-555-0173',
                        hintStyle: _hintStyle,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 17,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText,
            style: const TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _supplierNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _authApi.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SelectionArea(
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset('assets/images/login_bg.jpg', fit: BoxFit.cover),
            Container(color: Colors.white.withValues(alpha: 0.75)),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final horizontalPadding = constraints.maxWidth < 600
                      ? 16.0
                      : 24.0;

                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: horizontalPadding,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 48,
                      ),
                      child: Center(
                        child: Container(
                          width: 560,
                          padding: EdgeInsets.all(
                            constraints.maxWidth < 600 ? 24 : 40,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A000000),
                                offset: Offset(0, 4),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: _buildForm(),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Image.asset(
          'assets/icons/texora_logo.png',
          width: 160,
          height: 40,
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
        ),
        const SizedBox(height: 16),
        Text('Create your supplier account', style: AppTextStyles.pageTitle),
        const SizedBox(height: 6),
        Text(
          'A few details is all it takes to start receiving garment orders from brands worldwide.',
          style: AppTextStyles.sectionTitle.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 24),
        LabeledTextField(
          label: 'Supplier Name',
          hintText: 'Enter supplier name',
          controller: _supplierNameController,
          onChanged: (_) =>
              setState(() => _serverErrors.remove('supplierName')),
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText:
              _serverErrors['supplierName'] ??
              _requiredError(_supplierNameController),
        ),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Email',
          hintText: 'Enter your email',
          controller: _emailController,
          onChanged: (_) => setState(() => _serverErrors.remove('email')),
          keyboardType: TextInputType.emailAddress,
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText:
              _serverErrors['email'] ?? _requiredError(_emailController),
        ),
        const SizedBox(height: 16),
        _buildPhoneField(),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Password',
          hintText: 'Enter a password',
          controller: _passwordController,
          onChanged: (_) => setState(() {}),
          obscureText: _obscurePassword,
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText: _requiredError(_passwordController),
          suffix: _passwordVisibilityButton(
            obscure: _obscurePassword,
            onTap: () => setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Confirm Password',
          hintText: 'Enter confirm password',
          controller: _confirmPasswordController,
          onChanged: (_) => setState(() {}),
          obscureText: _obscureConfirmPassword,
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText: _confirmPasswordError,
          suffix: _passwordVisibilityButton(
            obscure: _obscureConfirmPassword,
            onTap: () => setState(
              () => _obscureConfirmPassword = !_obscureConfirmPassword,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: Checkbox(
                value: _acceptedTerms,
                onChanged: (value) =>
                    setState(() => _acceptedTerms = value ?? false),
                activeColor: AppColors.primary,
                fillColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? AppColors.primary
                      : const Color(0xFFD9D9D9),
                ),
                side: const BorderSide(color: Color(0x33000000)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(2),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('By continuing, you agree to our ', style: _labelStyle),
                  InkWell(
                    onTap: () {},
                    child: Text(
                      'Terms Condition',
                      style: _labelStyle.copyWith(color: AppColors.primary),
                    ),
                  ),
                  Text(' & ', style: _labelStyle),
                  InkWell(
                    onTap: () {},
                    child: Text(
                      'Privacy Policy.',
                      style: _labelStyle.copyWith(color: AppColors.primary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _SignupButton(
          onPressed: _isSubmitting ? null : _submit,
          isLoading: _isSubmitting,
        ),
        const SizedBox(height: 24),
        Center(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Already have an account? ',
                style: _labelStyle.copyWith(color: const Color(0xFF191919)),
              ),
              InkWell(
                onTap: () =>
                    web.window.location.assign(SupplierPaths.loginAsset),
                child: Text(
                  'Sign in',
                  style: _labelStyle.copyWith(color: AppColors.primary),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SignupButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool isLoading;

  const _SignupButton({required this.onPressed, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          width: double.infinity,
          height: 46,
          alignment: Alignment.center,
          child: Text(
            isLoading ? 'Signing up...' : 'Sign Up',
            style: AppTextStyles.buttonPrimary,
          ),
        ),
      ),
    );
  }
}
