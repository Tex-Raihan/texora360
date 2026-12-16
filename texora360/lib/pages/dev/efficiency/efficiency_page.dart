import 'package:flutter/material.dart';
import 'package:texora360/model/permission/permission_codes.dart';
import 'package:texora360/widgets/permission_guard.dart';

import '../../../model/efficiency/efficiency_other.dart';
import '../../../model/efficiency/efficiency_req_model.dart';
import '../../../services/fetchapi.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_text_styles.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/page_layout.dart';
import 'widgets/add_efficiency_other_dialog.dart';
import 'widgets/add_efficiency_dialog.dart';
import 'widgets/efficiency_other_table.dart';
import 'widgets/efficiency_table.dart';


class EfficiencyPage extends StatefulWidget {
  const EfficiencyPage({super.key});

  @override
  State<EfficiencyPage> createState() => _EfficiencyPageState();
}

class _EfficiencyPageState extends State<EfficiencyPage> {
  final FetchApi _fetchApi = FetchApi();
  List<EfficiencyReqModel> _efficiencyList = [];
  EfficiencyOther _efficiencyOther = const EfficiencyOther();
  bool _isLoading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final results = await Future.wait<Object>([
        _fetchApi.fetchEfficiencies(),
        _fetchApi.fetchEfficiencyOther(),
      ]);
      if (!mounted) return;
      setState(() {
        _efficiencyList = results[0] as List<EfficiencyReqModel>;
        _efficiencyOther = results[1] as EfficiencyOther;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load efficiency data: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _editEfficiencyOther() async {
    if (!await ensurePermission(context, PermissionCodes.effManageOtherData) || !mounted) {
      return;
    }
    final result = await showAddEfficiencyOtherDialog(
      context,
      efficiencyOther: _efficiencyOther,
    );
    if (result == null) return;
    try {
      final saved = await _fetchApi.saveEfficiencyOther(result);
      if (!mounted) return;
      setState(() => _efficiencyOther = saved);
      _showMessage(
        result.id == null ? 'Other data added' : 'Other data updated',
      );
    } catch (e) {
      _showMessage('Could not save other data: $e', isError: true);
    }
  }

  /// Opens the add/edit dialog and saves the result to the backend
  /// (POST for a new row, PUT for an existing one), then re-fetches so the
  /// table shows exactly what's stored, in the backend's SMV order.
  Future<void> _addOrEditEfficiency([EfficiencyReqModel? efficiency]) async {
    final code = efficiency == null
        ? PermissionCodes.effCreateEfficiency
        : PermissionCodes.effEditEfficiency;
    if (!await ensurePermission(context, code) || !mounted) return;
    final result = await showAddEfficiencyDialog(context, efficiency: efficiency);
    if (result == null) return;
    try {
      await _fetchApi.saveEfficiency(result);
      final list = await _fetchApi.fetchEfficiencies();
      if (!mounted) return;
      setState(() => _efficiencyList = list);
      _showMessage(result.id == null ? 'Efficiency added' : 'Efficiency updated');
    } catch (e) {
      _showMessage('Could not save efficiency: $e', isError: true);
    }
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      title: 'Efficiency Report',
      content: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_loadError!, style: AppTextStyles.subText),
                  const SizedBox(height: 12),
                  PrimaryButton(label: 'Retry', onPressed: _load),
                ],
              ),
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(
                    title: 'Other Data',
                    action: _efficiencyOther.isEmpty
                        ? PrimaryButton(
                            label: 'Add Other',
                            icon: Icons.add,
                            iconLeading: true,
                            onPressed: _editEfficiencyOther,
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (_efficiencyOther.isEmpty)
                    Text(
                      'No dollar rate / production cost / working time added yet.',
                      style: AppTextStyles.subText,
                    )
                  else
                    EfficiencyOtherTable(
                      efficiencyOther: _efficiencyOther,
                      onEdit: _editEfficiencyOther,
                    ),
                  const SizedBox(height: 32),
                  _SectionHeader(
                    title: 'Efficiency',
                    action: PrimaryButton(
                      label: 'Add Efficiency',
                      icon: Icons.add,
                      iconLeading: true,
                      onPressed: () => _addOrEditEfficiency(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  EfficiencyTable(
                    efficiencyList: _efficiencyList,
                    onEdit: _addOrEditEfficiency,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;

  const _SectionHeader({required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: AppTextStyles.sectionTitle.copyWith(color: AppColors.textPrimary),
          ),
        ),
        ?action,
      ],
    );
  }
}
