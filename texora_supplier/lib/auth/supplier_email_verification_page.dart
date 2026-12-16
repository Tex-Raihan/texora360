import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;

import 'package:texora360/services/auth_api.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';

class SupplierEmailVerificationPage extends StatefulWidget {
  final String email;

  const SupplierEmailVerificationPage({super.key, required this.email});

  @override
  State<SupplierEmailVerificationPage> createState() =>
      _SupplierEmailVerificationPageState();
}

class _SupplierEmailVerificationPageState
    extends State<SupplierEmailVerificationPage> {
  final _controllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());

  String get _otp => _controllers.map((controller) => controller.text).join();

  void _onOtpChanged(int index, String value) {
    setState(() {});
    if (value.isNotEmpty && index < _focusNodes.length - 1) {
      _focusNodes[index + 1].requestFocus();
    } else if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  final _authApi = AuthApi();
  bool _isBusy = false;

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// POST /supplier/verify-otp — the right code verifies the email and signs
  /// the supplier in, so the next step can save straight away.
  Future<void> _continue() async {
    if (_isBusy) return;
    if (_otp.length != 6) {
      _toast('Enter the 6-digit OTP');
      return;
    }

    setState(() => _isBusy = true);
    try {
      await _authApi.supplierVerifyOtp(widget.email, _otp);
      if (!mounted) return;
      context.go(SupplierPaths.generalInformation);
    } on AuthException catch (e) {
      if (mounted) _toast(e.message);
    } catch (e) {
      if (mounted) _toast('Could not verify the code: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// POST /supplier/resend-otp — at most once a minute.
  Future<void> _resend() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await _authApi.supplierResendOtp(widget.email);
      if (!mounted) return;
      for (final controller in _controllers) {
        controller.clear();
      }
      _focusNodes.first.requestFocus();
      _toast('A new code has been sent');
    } on AuthException catch (e) {
      if (mounted) _toast(e.message);
    } catch (e) {
      if (mounted) _toast('Could not resend the code: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  void dispose() {
    _authApi.close();
    for (final controller in _controllers) {
      controller.dispose();
    }
    for (final focusNode in _focusNodes) {
      focusNode.dispose();
    }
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
                  final mobile = constraints.maxWidth < 600;
                  return SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: mobile ? 16 : 24,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight - 48,
                      ),
                      child: Center(
                        child: Container(
                          width: 560,
                          height: mobile ? null : 446,
                          padding: EdgeInsets.all(mobile ? 24 : 40),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x1A000000),
                                offset: Offset(0, 4),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                          child: _buildContent(),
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

  Widget _buildContent() {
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
        Text('Verify Your Email', style: AppTextStyles.pageTitle),
        const SizedBox(height: 6),
        Text.rich(
          TextSpan(
            style: const TextStyle(
              fontWeight: FontWeight.w400,
              fontSize: 14,
              height: 1.2,
              letterSpacing: 0,
              color: AppColors.textSecondary,
            ),
            children: [
              const TextSpan(text: 'Enter code we’ve sent to your inbox, '),
              TextSpan(
                text: widget.email,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  height: 1.2,
                  letterSpacing: 0,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'OTP',
          style: AppTextStyles.fieldLabel.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final boxWidth = ((constraints.maxWidth - 40) / 6).clamp(
              40.0,
              60.0,
            );
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(
                6,
                (index) => _buildOtpBox(index, boxWidth),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        Center(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Don’t get the code? ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF191919),
                ),
              ),
              InkWell(
                onTap: _resend,
                child: const Text(
                  'Resend it.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        _VerificationButton(
          onPressed: _isBusy ? null : _continue,
          label: _isBusy ? 'Please wait...' : 'Continue',
        ),
        const SizedBox(height: 24),
        Center(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Already have an account? ',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF191919),
                ),
              ),
              InkWell(
                onTap: () =>
                    web.window.location.assign(SupplierPaths.loginAsset),
                child: const Text(
                  'Sign in',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOtpBox(int index, double width) {
    final filled = _controllers[index].text.isNotEmpty;
    return SizedBox(
      width: width,
      height: 50,
      child: TextField(
        controller: _controllers[index],
        focusNode: _focusNodes[index],
        autofocus: index == 0,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        textAlignVertical: TextAlignVertical.center,
        maxLength: 1,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (value) => _onOtpChanged(index, value),
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w500,
          color: Color(0xFF191919),
        ),
        decoration: InputDecoration(
          counterText: '',
          filled: true,
          fillColor: filled ? const Color(0xFFE9E9E9) : const Color(0xFFF9FAFB),
          contentPadding: EdgeInsets.zero,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(
              color: filled ? Colors.transparent : AppColors.border,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

class _VerificationButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;

  const _VerificationButton({required this.onPressed, required this.label});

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
          child: Text(label, style: AppTextStyles.buttonPrimary),
        ),
      ),
    );
  }
}
