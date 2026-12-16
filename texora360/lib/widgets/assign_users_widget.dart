import 'package:flutter/material.dart';
import '../data/mock_assign_users.dart';
import '../models/assign_user_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'buttons.dart';

/// "Assign Users" popup — e.g. opened from a Cost sheet's "Assign To"
/// button: a searchable checklist of process/team members, each togglable
/// with a per-user "Can View" / "Can Edit" access level once selected.
class AssignUsersDialog extends StatefulWidget {
  const AssignUsersDialog({super.key});

  @override
  State<AssignUsersDialog> createState() => _AssignUsersDialogState();
}

class _AssignUsersDialogState extends State<AssignUsersDialog> {
  List<AssignUser> _users = mockAssignUsers;
  String _query = '';

  List<AssignUser> get _visibleUsers => _query.isEmpty
      ? _users
      : _users.where((u) => u.name.toLowerCase().contains(_query.toLowerCase())).toList();

  bool get _allSelected => _users.every((u) => u.selected);

  void _toggleAll(bool value) {
    setState(() => _users = _users.map((u) => u.copyWith(selected: value)).toList());
  }

  void _toggleUser(String name, bool value) {
    setState(() => _users = _users.map((u) => u.name == name ? u.copyWith(selected: value) : u).toList());
  }

  void _setAccess(String name, AssignAccessLevel access) {
    setState(() => _users = _users.map((u) => u.name == name ? u.copyWith(access: access) : u).toList());
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: 495,
        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: double.infinity,
              color: const Color(0x1A000000),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Text(
                    'Assign Users',
                    style: AppTextStyles.pageTitle.copyWith(fontSize: 18, fontWeight: FontWeight.w500, height: 1.2),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Icon(Icons.close, size: 20, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 38,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0x0D000000),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x33000000)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search, size: 18, color: AppColors.textSecondary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            onChanged: (value) => setState(() => _query = value),
                            style: AppTextStyles.searchHint.copyWith(color: AppColors.textPrimary),
                            cursorColor: AppColors.primary,
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'search by name',
                              hintStyle: AppTextStyles.searchHint,
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(color: const Color(0x1A000000), borderRadius: BorderRadius.circular(6)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'PROCESS NAME',
                            style: AppTextStyles.tableHeader.copyWith(fontSize: 16, fontWeight: FontWeight.w400, height: 1.2),
                          ),
                        ),
                        _CheckboxDot(value: _allSelected, onChanged: _toggleAll),
                      ],
                    ),
                  ),
                  for (final user in _visibleUsers) ...[
                    const Divider(height: 1, color: AppColors.border),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text('${user.name} (${user.role})', style: AppTextStyles.tableData.copyWith(fontSize: 14)),
                          ),
                          if (user.selected) ...[
                            _AccessDropdown(
                              value: user.access,
                              onChanged: (access) => _setAccess(user.name, access),
                            ),
                            const SizedBox(width: 12),
                          ],
                          _CheckboxDot(value: user.selected, onChanged: (v) => _toggleUser(user.name, v)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Center(
                    child: PrimaryButton(label: 'Assign', onPressed: () => Navigator.of(context).pop()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A 16×16 checkbox built by hand rather than [Checkbox] — Flutter's stock
/// widget has an internal 18px minimum glyph size that can't be shrunk to
/// match the design's exact 16×16/radius-2/1px-border spec.
class _CheckboxDot extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _CheckboxDot({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(2),
      child: Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: value ? AppColors.primary : const Color(0x33000000),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: const Color(0x80000000)),
        ),
        child: value ? const Icon(Icons.check, size: 12, color: Colors.white) : null,
      ),
    );
  }
}

class _AccessDropdown extends StatelessWidget {
  final AssignAccessLevel value;
  final ValueChanged<AssignAccessLevel> onChanged;

  const _AccessDropdown({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<AssignAccessLevel>(
      onSelected: onChanged,
      offset: const Offset(0, 32),
      itemBuilder: (context) => AssignAccessLevel.values
          .map(
            (level) => PopupMenuItem<AssignAccessLevel>(
              value: level,
              height: 36,
              child: Text(level.label, style: AppTextStyles.dropdownLabel),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: AppColors.buttonSecondaryBg, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value.label, style: AppTextStyles.dropdownLabel.copyWith(fontSize: 12)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down, size: 16, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
