import 'package:flutter/material.dart';
import 'package:texora360/data/supplier_business_options.dart';
import 'package:texora360/model/cost_sheet/material_master_list.dart';
import 'package:texora360/model/status/statusmap.dart';
import 'package:texora360/model/supplier/supplier_business_change_model.dart';
import 'package:texora360/model/supplier/supplier_model.dart';
import 'package:texora360/services/fetchapi.dart';
import 'package:texora360/widgets/confirmation_popup.dart';
import 'package:texora360/widgets/supplier_business_config_section.dart';
import 'package:texora360/widgets/supplier_business_row_dialog.dart';

/// The Profile's Business Configuration: the supplier's rows with their
/// approval status, and — once the supplier is approved — + Add, Edit and
/// Delete. Each change is sent for approval (Source → Audit → CEO); bids
/// keep matching the approved rows until the CEO approves it. [onChanged]
/// reloads the page after a request.
class ProfileBusinessConfiguration extends StatefulWidget {
  final FetchApi api;
  final Supplier supplier;
  final List<SupplierBusinessConfigChange> changes;
  final Future<void> Function() onChanged;

  const ProfileBusinessConfiguration({
    super.key,
    required this.api,
    required this.supplier,
    required this.changes,
    required this.onChanged,
  });

  @override
  State<ProfileBusinessConfiguration> createState() =>
      _ProfileBusinessConfigurationState();
}

class _ProfileBusinessConfigurationState
    extends State<ProfileBusinessConfiguration> {
  /// The lists behind the sub-category dropdowns, loaded on first use.
  final Map<String, TrimMasterList> _masters = {};
  final Map<String, List<String>> _usedNames = {};
  bool _listsLoaded = false;
  bool _busy = false;

  static const _sentNote =
      'Changes are sent for approval (Source → Audit → CEO). Bid invitations '
      'use your current configuration until the change is approved.';

  bool get _editable => widget.supplier.status == supplierActiveStatus;

  Future<void> _loadLists() async {
    if (_listsLoaded) return;
    for (final section in supplierMasterListSections) {
      try {
        _masters[section] = await widget.api.fetchPortalMaterialMasterList(
          section,
        );
      } catch (_) {
        // That section's sub-category list stays empty.
      }
    }
    for (final section in supplierNamedSections) {
      try {
        _usedNames[section] = await widget.api.fetchBusinessItemNames(
          section,
          portal: true,
        );
      } catch (_) {
        // No suggestions; a name can still be typed.
      }
    }
    _listsLoaded = true;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _messageOf(Object e) => e is BuyerApiException ? e.message : '$e';

  /// Sends one request; returns an error message, or null once sent.
  Future<String?> _request(
    String action, {
    int? configId,
    SupplierBusinessConfig? row,
    SupplierBusinessConfigChange? replaces,
  }) async {
    try {
      await widget.api.requestMyBusinessConfigChange(
        action: action,
        configId: configId,
        row: row,
      );
      // A rejected add sent again replaces the rejected one.
      if (replaces != null) {
        try {
          await widget.api.withdrawMyBusinessConfigChange(replaces.id);
        } catch (_) {
          // It just stays listed until dismissed.
        }
      }
      return null;
    } catch (e) {
      return _messageOf(e);
    }
  }

  /// What the table's rows other than [self] hold (#1795), numbered as the
  /// table shows them: each row's live values and an open edit's proposed
  /// ones. A rejected add holds nothing.
  List<SupplierBusinessTaken> _takenExcept(SupplierBusinessViewRow? self) {
    bool isSelf(SupplierBusinessViewRow r) {
      if (self == null) return false;
      final live = r.live, selfLive = self.live;
      if (live != null || selfLive != null) {
        return live != null &&
            selfLive != null &&
            live.meta.id == selfLive.meta.id;
      }
      return r.change?.id == self.change?.id;
    }

    final rows = supplierBusinessConfigView(
      widget.supplier.businessConfigs,
      widget.changes,
    );
    return [
      for (var i = 0; i < rows.length; i++)
        if (!isSelf(rows[i]) &&
            !(rows[i].live == null &&
                rows[i].state == SupplierBusinessRowState.rejected)) ...[
          SupplierBusinessTaken.fromConfig(rows[i].values, i + 1),
          if (rows[i].previous != null)
            SupplierBusinessTaken.fromConfig(rows[i].previous!, i + 1),
        ],
    ];
  }

  Future<void> _openDialog({
    required String title,
    required Future<String?> Function(SupplierBusinessConfig row) onSubmit,
    SupplierBusinessConfig? initial,
    SupplierBusinessViewRow? self,
  }) async {
    setState(() => _busy = true);
    await _loadLists();
    if (!mounted) return;
    setState(() => _busy = false);
    final sent = await showSupplierBusinessRowDialog(
      context,
      title: title,
      submitLabel: 'Send for Approval',
      masters: _masters,
      usedNames: _usedNames,
      initial: initial,
      note: _sentNote,
      onSubmit: onSubmit,
      taken: _takenExcept(self),
    );
    if (!sent || !mounted) return;
    _toast(
      'Sent for approval — bids use your current configuration until it is '
      'approved.',
    );
    await widget.onChanged();
  }

  Future<void> _add() => _openDialog(
    title: 'Add Business Configuration',
    onSubmit: (row) => _request(supplierBusinessChangeAdd, row: row),
  );

  Future<void> _edit(SupplierBusinessViewRow row) {
    final change = row.change;
    final live = row.live;
    // A rejected add is sent again as a new add.
    if (live == null && change != null) {
      return _openDialog(
        title: 'Edit Business Configuration',
        initial: change.proposed,
        self: row,
        onSubmit: (values) => _request(
          supplierBusinessChangeAdd,
          row: values,
          replaces: change,
        ),
      );
    }
    final initial =
        row.state == SupplierBusinessRowState.rejected &&
            change?.action == supplierBusinessChangeEdit
        ? change!.proposed
        : live!;
    return _openDialog(
      title: 'Edit Business Configuration',
      initial: initial,
      self: row,
      onSubmit: (values) => _request(
        supplierBusinessChangeEdit,
        configId: live!.meta.id,
        row: values,
      ),
    );
  }

  Future<void> _delete(SupplierBusinessViewRow row) async {
    final live = row.live;
    if (live == null) return;
    final ok = await showConfirmationPopup(
      context,
      message:
          'Ask to remove ${supplierBusinessConfigSummary(live)}?\n\n'
          'It stays in your configuration until the CEO approves the removal.',
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final error = await _request(
      supplierBusinessChangeDelete,
      configId: live.meta.id,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (error != null) {
      _toast(error);
      return;
    }
    _toast('Removal sent for approval.');
    await widget.onChanged();
  }

  /// Withdraws a change Source hasn't reviewed, or hides a rejected one.
  Future<void> _withdraw(SupplierBusinessConfigChange change) async {
    setState(() => _busy = true);
    try {
      await widget.api.withdrawMyBusinessConfigChange(change.id);
      if (!mounted) return;
      _toast(change.isOpen ? 'Request withdrawn.' : 'Dismissed.');
      await widget.onChanged();
    } catch (e) {
      if (mounted) _toast(_messageOf(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _iconAction(IconData icon, String tooltip, VoidCallback onTap) =>
      IconButton(
        tooltip: tooltip,
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 18, color: const Color(0xFF4B5563)),
        splashRadius: 18,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      );

  Widget _textAction(String label, VoidCallback onTap) => TextButton(
    onPressed: _busy ? null : onTap,
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(0, 30),
      textStyle: const TextStyle(fontSize: 12),
    ),
    child: Text(label),
  );

  Widget _action(SupplierBusinessViewRow row) {
    if (!_editable) return const Text('-');
    final change = row.change;
    switch (row.state) {
      case SupplierBusinessRowState.approved:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _iconAction(Icons.edit_outlined, 'Edit', () => _edit(row)),
            _iconAction(Icons.delete_outline, 'Delete', () => _delete(row)),
          ],
        );
      case SupplierBusinessRowState.pending:
        if (change != null &&
            change.status == supplierBusinessChangePendingSource) {
          return _textAction('Withdraw', () => _withdraw(change));
        }
        return const Text('-');
      case SupplierBusinessRowState.rejected:
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _iconAction(Icons.edit_outlined, 'Edit and send again', () => _edit(row)),
            _iconAction(Icons.close, 'Dismiss', () => _withdraw(change!)),
          ],
        );
    }
  }

  Widget _headerButton(String label, IconData icon, VoidCallback onTap) =>
      TextButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 16),
        label: Text(label),
        style: TextButton.styleFrom(
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final rows = supplierBusinessConfigView(
      widget.supplier.businessConfigs,
      widget.changes,
    );
    return SupplierBusinessConfigSection(
      rows: rows,
      actionBuilder: _action,
      headerActions: [
        _headerButton(
          'History',
          Icons.history,
          () => showSupplierBusinessHistoryDialog(context, widget.changes),
        ),
        if (_editable) _headerButton('Add', Icons.add, _add),
      ],
    );
  }
}
