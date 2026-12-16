import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../services/auth_storage.dart';
import '../../../services/auth_api.dart';
import '../../../models/nav_item.dart';
import '../../../services/permission_service.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/input_form_fields.dart';

/// Full-width blue pill "Sign In" button — the design's stadium shape
/// doesn't match [PrimaryButton]'s rounded-rect/black default, so this is a
/// one-off local widget rather than an extension of that shared button.
class _SignInButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const _SignInButton({required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onPressed,
        child: Container(
          height: 46,
          alignment: Alignment.center,
          child: Text(label, style: AppTextStyles.buttonPrimary),
        ),
      ),
    );
  }
}

/// The pre-auth sign-in screen: a wool/yarn background photo washed out
/// behind a centered white card (logo, heading, Employee ID/Email +
/// Password fields, and the Sign In button).
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const _rememberMeKey = 'login_remember_me';
  static const _savedEmployeeKey = 'login_saved_employee';

  static final _labelStyle = AppTextStyles.fieldLabel.copyWith(fontSize: 12, fontWeight: FontWeight.w500,);
  static const _hintStyle = TextStyle(
    fontWeight: FontWeight.w400,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF9F9F9F),
  );

  final _employeeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _authApi = AuthApi();
  bool _obscurePassword = true;
  bool _rememberMe = false;
  bool _isSigningIn = false;

  @override
  void initState() {
    super.initState();
    _loadSavedCredentials();
  }

  Future<void> _loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    final rememberMe = prefs.getBool(_rememberMeKey) ?? false;
    if (!rememberMe || !mounted) return;
    setState(() {
      _rememberMe = true;
      _employeeController.text = prefs.getString(_savedEmployeeKey) ?? '';
      // Deliberately not restoring a saved password: it used to be kept in
      // plaintext SharedPreferences, a real credential-storage smell.
      // "Remember me" now only pre-fills the identifier.
    });
  }

  Future<void> _onRememberMeChanged(bool value) async {
    setState(() => _rememberMe = value);
    final prefs = await SharedPreferences.getInstance();
    if (value) {
      await prefs.setBool(_rememberMeKey, true);
      await prefs.setString(_savedEmployeeKey, _employeeController.text);
    } else {
      await prefs.remove(_rememberMeKey);
      await prefs.remove(_savedEmployeeKey);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Calls backend2's POST /login (via [AuthApi], which persists the
  /// returned access/refresh tokens on success) and, only once that
  /// actually succeeds, navigates on and — if "Remember me" is checked —
  /// saves the identifier for next time.
  Future<void> _onSignIn() async {
    if (_isSigningIn) return;

    final email = _employeeController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      _toast('Enter your employee id/email and password');
      return;
    }

    setState(() => _isSigningIn = true);
    try {
      await _authApi.login(email, password);
      // Login stored the role's permission codes; take them now.
      if (mounted) await context.read<PermissionService>().load();

      final prefs = await SharedPreferences.getInstance();
      if (_rememberMe) {
        await prefs.setBool(_rememberMeKey, true);
        await prefs.setString(_savedEmployeeKey, email);
      } else {
        await prefs.remove(_rememberMeKey);
        await prefs.remove(_savedEmployeeKey);
      }

      if (!mounted) return;
      // Start on the first page the role may open — the Dashboard when it
      // has it (see firstAllowedRoute).
      final permissions = context.read<PermissionService>();
      // CAD and Head of CAD land on the CAD Dashboard.
      final role = (await AuthStorage.role)?.trim().toLowerCase();
      if (!mounted) return;
      if (role == 'cad' || role == 'head of cad') {
        context.go('/dev/consumption-control/cad-dashboard');
        return;
      }
      context.go(firstAllowedRoute(permissions.can) ?? '/dev/dashboard');
    } on AuthException catch (e) {
      if (!mounted) return;
      _toast(e.message);
    } catch (e) {
      if (!mounted) return;
      _toast('Sign in failed: $e');
    } finally {
      if (mounted) setState(() => _isSigningIn = false);
    }
  }

  @override
  void dispose() {
    _employeeController.dispose();
    _passwordController.dispose();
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
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: 560,
                padding: const EdgeInsets.all(40),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A000000),
                      offset: Offset(0, 4),
                      blurRadius: 10,
                      spreadRadius: 0,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Image.asset(
                      'assets/icons/texora_logo.png',
                      width: 160,
                      height: 40,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(height: 8),
                    Text('Welcome Back!', style: AppTextStyles.pageTitle),
                    const SizedBox(height: 6),
                    Text(
                      'Sign in to access your dashboard.',
                      style: AppTextStyles.sectionTitle.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 24),
                    LabeledTextField(
                      label: 'Employee ID or Email',
                      hintText: 'Enter your employee id or email',
                      controller: _employeeController,
                      labelStyle: _labelStyle,
                      hintStyle: _hintStyle,
                    ),
                    const SizedBox(height: 16),
                    LabeledTextField(
                      label: 'Password',
                      hintText: 'Enter a password',
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      labelStyle: _labelStyle,
                      hintStyle: _hintStyle,
                      suffix: InkWell(
                        onTap: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                        child: Icon(
                          _obscurePassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () => _onRememberMeChanged(!_rememberMe),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: Checkbox(
                              value: _rememberMe,
                              onChanged: (v) =>
                                  _onRememberMeChanged(v ?? false),
                              activeColor: AppColors.primary,
                              fillColor: WidgetStateProperty.resolveWith(
                                (states) =>
                                    states.contains(WidgetState.selected)
                                    ? AppColors.primary
                                    : const Color(0xFFD9D9D9),
                              ),
                              side: const BorderSide(
                                color: Color(0x33000000),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(2),
                              ),
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('Remember me', style: _labelStyle),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    _SignInButton(
                      label: _isSigningIn ? 'Signing in...' : 'Sign In',
                      onPressed: _isSigningIn ? null : _onSignIn,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
