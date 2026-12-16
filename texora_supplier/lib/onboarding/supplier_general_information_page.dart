import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:texora_supplier/supplier_paths.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:web/web.dart' as web;

import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/utility/file_download.dart' show remoteFileNameFrom;
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/widgets/filter_dropdown_widget.dart';
import 'package:texora360/widgets/input_form_fields.dart';

class SupplierGeneralInformationPage extends StatefulWidget {
  const SupplierGeneralInformationPage({super.key});

  @override
  State<SupplierGeneralInformationPage> createState() =>
      _SupplierGeneralInformationPageState();
}

class _SupplierGeneralInformationPageState
    extends State<SupplierGeneralInformationPage> {
  static const _labelStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    height: 1.2,
    letterSpacing: 0,
    color: Color(0xFF3E3E3E),
  );
  static const _hintStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.2,
    color: Color(0xFF9F9F9F),
  );

  final _employeesController = TextEditingController();
  final _websiteController = TextEditingController();
  final _addressController = TextEditingController();
  final _yearController = TextEditingController();

  String? _country;
  String? _city;
  String? _factoryType;
  String? _profileFileName;
  bool _showValidation = false;

  static const _cities = <String, List<String>>{
    'Bangladesh': ['Dhaka', 'Chattogram', 'Gazipur', 'Narayanganj'],
    'United States': ['New York', 'Los Angeles', 'Chicago', 'Houston'],
    'United Kingdom': ['London', 'Manchester', 'Birmingham', 'Leeds'],
    'India': ['Delhi', 'Mumbai', 'Bengaluru', 'Kolkata'],
  };

  String? _requiredText(TextEditingController controller) {
    if (!_showValidation || controller.text.trim().isNotEmpty) return null;
    return 'This field is required';
  }

  final _fetchApi = FetchApi();
  String _profileUrl = '';
  bool _isUploading = false;
  bool _isSubmitting = false;



  static const _factoryTypes = [
    'Fabric',
    'Trims & Accessories',
    'Services',
    
  ];

  @override
  void initState() {
    super.initState();
    _loadApplication();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// GET /supplier-portal/me — sends an application already in review or
  /// active on to the result page, and otherwise fills the form with
  /// whatever was saved earlier (or tells a rejected supplier why).
  Future<void> _loadApplication() async {
    try {
      final supplier = await _fetchApi.fetchMySupplier();
      if (!mounted) return;
      if (supplier.status == supplierAddStatus ||
          supplier.status == supplierSentForApprovalStatus ||
          supplier.status == supplierActiveStatus) {
        context.go(SupplierPaths.applicationSubmitted);
        return;
      }
      setState(() {
        if (supplier.employeeCount > 0) {
          _employeesController.text = '${supplier.employeeCount}';
        }
        _websiteController.text = supplier.website;
        _addressController.text = supplier.address;
        if (supplier.yearEstablished > 0) {
          _yearController.text = '${supplier.yearEstablished}';
        }
        if (_cities.containsKey(supplier.country)) {
          _country = supplier.country;
          if (_cities[supplier.country]!.contains(supplier.city)) {
            _city = supplier.city;
          }
        }
        if (_factoryTypes.contains(supplier.factoryType)) {
          _factoryType = supplier.factoryType;
        }
        _profileUrl = supplier.documents.urlFor(
          SupplierDocumentSlot.businessProfile,
        );
        if (_profileUrl.isNotEmpty) {
          _profileFileName = remoteFileNameFrom(_profileUrl);
        }
      });
      if (supplier.status == supplierRejectedStatus &&
          supplier.rejectionReason.isNotEmpty) {
        _toast('Application sent back: ${supplier.rejectionReason}');
      }
    } catch (_) {
      // Not signed in as a supplier (or the server is unreachable): the form
      // still renders, and saving reports the problem.
    }
  }

  /// Uploads the picked file through POST /supplier-portal/upload and keeps
  /// the hosted URL for the PATCH.
  Future<void> _pickProfile() async {
    if (_isUploading) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();

    setState(() => _isUploading = true);
    try {
      final url = await _fetchApi.uploadFile(
        bytes,
        picked.name,
        path: '/supplier-portal/upload',
      );
      if (url.isEmpty) throw StateError('Upload returned no file URL');
      if (!mounted) return;
      setState(() {
        _profileUrl = url;
        _profileFileName = picked.name;
      });
    } catch (e) {
      if (mounted) _toast('Failed to upload the business profile: $e');
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  String get _websiteForSave {
    final value = _websiteController.text.trim();
    if (value.isEmpty || value.contains('://')) return value;
    return 'https://$value';
  }

  /// PATCH /supplier-portal/me/general, then on to Commercial Information.
  Future<void> _submit() async {
    if (_isSubmitting) return;
    setState(() => _showValidation = true);
    final year = int.tryParse(_yearController.text.trim()) ?? 0;
    final valid =
        _employeesController.text.trim().isNotEmpty &&
        _websiteController.text.trim().isNotEmpty &&
        _country != null &&
        _city != null &&
        _addressController.text.trim().isNotEmpty &&
        _factoryType != null &&
        year >= 1800 &&
        year <= 2100 &&
        _profileUrl.isNotEmpty;
    if (!valid) {
      _toast('Please complete all required fields');
      return;
    }
    if (_isUploading) {
      _toast('Please wait for the upload to finish');
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _fetchApi.patchMySupplierGeneral({
        'website': _websiteForSave,
        'employeeCount': int.tryParse(_employeesController.text.trim()) ?? 0,
        'country': _country,
        'city': _city,
        'factoryType': _factoryType,
        'yearEstablished': year,
        'address': _addressController.text.trim(),
        'businessProfileUrl': _profileUrl,
      });
      if (!mounted) return;
      context.go(SupplierPaths.commercialInformation);
    } on BuyerApiException catch (e) {
      if (!mounted) return;
      final fieldErrors = e.fieldErrors;
      _toast(
        fieldErrors != null && fieldErrors.isNotEmpty
            ? fieldErrors.map((fe) => fe.message).join(', ')
            : e.message,
      );
    } catch (e) {
      if (mounted) _toast('Failed to save: $e');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  void dispose() {
    _fetchApi.close();
    _employeesController.dispose();
    _websiteController.dispose();
    _addressController.dispose();
    _yearController.dispose();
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
                          width: 602,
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
        Text(
          'Complete Your General Information',
          style: AppTextStyles.pageTitle,
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the required information below to register. You can change it anytime you want.',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            height: 1.2,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 24),
        LabeledTextField(
          label: 'Number of Employees',
          hintText: 'Enter your employee numbers',
          controller: _employeesController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => setState(() {}),
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText: _requiredText(_employeesController),
        ),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Website',
          hintText: 'Add a website link',
          controller: _websiteController,
          keyboardType: TextInputType.url,
          onChanged: (_) => setState(() {}),
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText: _requiredText(_websiteController),
        ),
        const SizedBox(height: 16),
        _LabeledRegistrationDropdown(
          label: 'Country',
          hint: 'Select your country name',
          value: _country,
          options: _cities.keys.toList(),
          showError: _showValidation && _country == null,
          onChanged: (value) => setState(() {
            _country = value;
            _city = null;
          }),
        ),
        const SizedBox(height: 16),
        _LabeledRegistrationDropdown(
          label: 'City',
          hint: 'Select your city name',
          value: _city,
          options: _country == null ? const [] : _cities[_country]!,
          showError: _showValidation && _city == null,
          onChanged: _country == null
              ? null
              : (value) => setState(() => _city = value),
        ),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Address',
          hintText: 'Enter your address here...',
          controller: _addressController,
          onChanged: (_) => setState(() {}),
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          height: 120,
          minLines: 4,
          maxLines: 5,
          textAlignVertical: TextAlignVertical.top,
          contentPadding: const EdgeInsets.all(16),
          errorText: _requiredText(_addressController),
        ),
        const SizedBox(height: 16),
        _LabeledRegistrationDropdown(
          label: 'Factory Type',
          hint: 'Select your factory type',
          value: _factoryType,
          options: _factoryTypes,
          showError: _showValidation && _factoryType == null,
          onChanged: (value) => setState(() => _factoryType = value),
        ),
        const SizedBox(height: 16),
        LabeledTextField(
          label: 'Year of Established',
          hintText: 'Enter a year',
          controller: _yearController,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          onChanged: (_) => setState(() {}),
          labelStyle: _labelStyle,
          hintStyle: _hintStyle,
          isRequired: true,
          errorText: _requiredText(_yearController),
        ),
        const SizedBox(height: 16),
        _buildUploadField(),
        const SizedBox(height: 24),
        _SubmitButton(
          onPressed: _isSubmitting ? null : _submit,
          label: _isSubmitting ? 'Saving...' : 'Submit',
        ),
        const SizedBox(height: 24),
        Center(
          child: Wrap(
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

  Widget _buildUploadField() {
    final showError = _showValidation && _profileUrl.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: _labelStyle,
            children: const [
              TextSpan(text: 'Upload your business profile'),
              TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _pickProfile,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            width: double.infinity,
            height: 53,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE9F3FF),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: showError ? Colors.red : const Color(0xFFC0DCFF),
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  offset: Offset(0, 1),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 102,
                  height: 29,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE9F3FF),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFC0DCFF)),
                  ),
                  child: Text(
                    _isUploading
                        ? 'Uploading...'
                        : (_profileFileName ?? 'Select files...'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                      height: 1.2,
                      letterSpacing: 0,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Drag and drop files here',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: _hintStyle.copyWith(
                      fontSize: 12,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (showError) ...[
          const SizedBox(height: 4),
          const Text(
            'This field is required',
            style: TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class _LabeledRegistrationDropdown extends StatelessWidget {
  final String label;
  final String hint;
  final String? value;
  final List<String> options;
  final ValueChanged<String?>? onChanged;
  final bool showError;

  const _LabeledRegistrationDropdown({
    required this.label,
    required this.hint,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.showError,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: _SupplierGeneralInformationPageState._labelStyle,
            children: [
              TextSpan(text: label),
              const TextSpan(
                text: ' *',
                style: TextStyle(color: Colors.red),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: showError ? Colors.red : const Color(0x1A000000),
            ),
          ),
          child: FilterDropdownWidget(
            label: value ?? hint,
            options: options,
            onSelected: onChanged,
            searchable: true,
            width: double.infinity,
            height: 48,
            padding: EdgeInsets.zero,
            backgroundColor: Colors.transparent,
            borderColor: Colors.transparent,
            labelStyle: value == null
                ? _SupplierGeneralInformationPageState._hintStyle
                : const TextStyle(fontSize: 12),
            trailing: Image.asset(
              'assets/icons/arrow.png',
              width: 12,
              height: 6,
              color: const Color(0xFF191919),
            ),
          ),
        ),
        if (showError) ...[
          const SizedBox(height: 4),
          const Text(
            'This field is required',
            style: TextStyle(color: Colors.red, fontSize: 11),
          ),
        ],
      ],
    );
  }
}

class _SubmitButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;

  const _SubmitButton({required this.onPressed, required this.label});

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
