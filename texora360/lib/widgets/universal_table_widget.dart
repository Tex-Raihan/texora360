import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show listEquals, mapEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import '../data/mock_order_form_options.dart';
import '../models/challan_record_model.dart';
import '../models/cost_sheet_row_model.dart';
import '../models/order_model.dart';
import '../models/price_quotation_approval_model.dart';
import '../models/price_quotation_row_model.dart';
import '../models/tna_row_model.dart';
import '../model/po_order_book/po_order_book_model.dart';
import '../model/po_order_book/po_order_book_record_meta_model.dart';
import '../model/status/statusmap.dart' show PoStatus;
import 'attachment_viewer.dart';
import 'po_workflow_widgets.dart' show PoStatusPill, poMoney, poDateTime;
import '../services/fetchapi.dart';
import '../services/table_filter_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'ai_created_badge.dart';
import '../utility/responsive.dart';
import '../utility/table_values.dart';
import 'buttons.dart';
import 'confirmation_popup.dart';
import 'filter_dropdown_widget.dart';
import 'filter_widget.dart';
import 'icon_widgets.dart';
import 'input_form_fields.dart';
import 'pagination_widget.dart';
import 'row_action_menu.dart';
import 'selecting_and_copying_text.dart';
import 'server_table/server_filter_popup.dart';
import 'server_table/server_list.dart';

// ═══════════════════════════════════════════════════════════════════
// TableSelectField (unchanged)
// ═══════════════════════════════════════════════════════════════════
class TableSelectField extends StatelessWidget {
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String>? onSelected;
  final TextStyle? hintStyle;

  /// Caps the open menu's height; anything past it scrolls inside the menu
  /// (the popup's own SingleChildScrollView). Null lets it grow to fit.
  final double? menuMaxHeight;

  /// Opens the choices as a searchable menu (a search box above the list)
  /// instead of a plain popup — for the long lists, e.g. Add Fabric's Type.
  final bool searchable;

  /// Widens the searchable menu to show its longest option in full.
  final bool fitMenuToOptions;

  /// Searchable menu only: see [FilterDropdownWidget.optionLabel].
  final String Function(String option)? optionLabel;

  /// Searchable menu only: puts a Clear button beside the search box while a
  /// value is selected; it empties the field through this.
  final VoidCallback? onCleared;

  /// Searchable menu only: see [FilterDropdownWidget.menuExtraWidth].
  final double menuExtraWidth;
  final double menuExtraDrop;

  /// Searchable menu only: the arrow sits right after the value.
  final bool arrowNextToLabel;

  /// Overrides for a table whose other cells are smaller: the text size, the
  /// hint and value colours, and the arrow's size and colour. Null keeps the
  /// field's usual look.
  final double? fontSize;
  final Color? hintColor;
  final Color? valueColor;
  final double? arrowSize;
  final Color? arrowColor;

  const TableSelectField({
    super.key,
    required this.hintText,
    required this.value,
    required this.options,
    this.onSelected,
    this.hintStyle,
    this.menuMaxHeight,
    this.searchable = false,
    this.fitMenuToOptions = false,
    this.optionLabel,
    this.onCleared,
    this.menuExtraWidth = 0,
    this.menuExtraDrop = 0,
    this.arrowNextToLabel = false,
    this.fontSize,
    this.hintColor,
    this.valueColor,
    this.arrowSize,
    this.arrowColor,
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final fieldHeight = isLaptop ? 32.0 : 40.0;
    final resolvedArrowSize = arrowSize ?? (isLaptop ? 8.0 : 12.0);

    final baseStyle = (hintStyle ?? AppTextStyles.dropdownLabel).copyWith(
      fontSize: fontSize ?? (isLaptop ? 12 : 14),
    );
    final valueStyle = baseStyle.copyWith(
      color: valueColor ?? AppColors.textPrimary,
    );
    final resolvedHintStyle = baseStyle.copyWith(
      color: hintColor ?? AppColors.textSecondary,
    );
    // The popup menu sits on a white surface, so option labels can't inherit
    // the pale hint colour coming in through [hintStyle] — they'd be invisible.
    final menuItemStyle = baseStyle.copyWith(
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w500,
    );

    if (searchable) {
      // FilterDropdownWidget already owns the searchable menu (and the
      // scroll-into-view that keeps it under the cell); stripped of its
      // box it reads exactly like the plain cell next to it.
      return FilterDropdownWidget(
        label: value ?? hintText,
        options: options,
        onSelected: onSelected,
        width: double.infinity,
        height: fieldHeight,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        backgroundColor: Colors.transparent,
        borderColor: Colors.transparent,
        borderRadius: 0,
        labelStyle: value == null ? resolvedHintStyle : valueStyle,
        trailingIconSize: resolvedArrowSize,
        trailingIconColor: arrowColor,
        optionStyle: menuItemStyle,
        optionHeight: 32,
        menuListMaxHeight: menuMaxHeight,
        searchable: true,
        forceOpenBelow: true,
        fitMenuToOptions: fitMenuToOptions,
        optionLabel: optionLabel,
        onClear: value == null ? null : onCleared,
        menuExtraWidth: menuExtraWidth,
        menuExtraDrop: menuExtraDrop,
        arrowNextToLabel: arrowNextToLabel,
      );
    }

    return PopupMenuButton<String>(
      onSelected: onSelected,
      tooltip: '',
      offset: Offset(0, isLaptop ? 36 : 44),
      constraints: BoxConstraints(
        minWidth: 0,
        maxHeight: menuMaxHeight ?? double.infinity,
      ),
      itemBuilder: (context) => options
          .map(
            (option) => PopupMenuItem<String>(
              value: option,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(option, style: menuItemStyle),
            ),
          )
          .toList(),
      child: SizedBox(
        width: double.infinity,
        height: fieldHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                // Selectable and copyable by dragging; a plain click still opens
                // the menu (the label catches it, see SelectableClickLabel).
                child: Builder(
                  builder: (menuContext) => SelectableClickLabel(
                    onClick: () => menuContext
                        .findAncestorStateOfType<PopupMenuButtonState<String>>()
                        ?.showButtonMenu(),
                    child: Text(
                      value ?? hintText,
                      style: value == null ? resolvedHintStyle : valueStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Image.asset(
                'assets/icons/below_icon.png',
                width: resolvedArrowSize,
                height: resolvedArrowSize,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One column of an [AddTableRowsDialog]'s input table: a [TableSelectField]
/// when built via [AddRowField.dropdown], or a [TableTextField] via
/// [AddRowField.text] — e.g. "Department" (dropdown) vs. "SMV" (text).
enum AddRowFieldKind {
  text,
  dropdown,
  date,
  currency,
  image,
  generated,
  suggested,
}

/// "Add <section>" popup opened from a [CollapsibleCard]'s leading `+`
/// button (e.g. "Operational Breakdown:", "Value Addition:"): a table of
/// [fields] where every cell is an input, one row per item being added.
/// Tapping "Add Now" (or the header's `+`) appends another blank row —
/// there's no separate submit step in the design this mirrors.
class AddTableRowsDialog extends StatefulWidget {
  final String title;
  final List<AddRowField> fields;
  final bool showActionsColumn;

  /// Whether each row's Action cell shows the comment icon beside delete.
  final bool showRowComment;
  final double maxWidth;
  final String submitLabel;
  final Widget? header;
  final ValueChanged<List<Map<String, String>>>? onSubmit;

  /// Rows (field label -> value) to start with instead of one blank row —
  /// set when the popup edits existing rows.
  final List<Map<String, String>>? initialRows;

  /// Whether the title's `+` (append a blank row) shows; an edit popup
  /// hides it so only the rows being edited are submitted.
  final bool showAddRowButton;

  /// Whether a row's delete button asks for confirmation first.
  final bool confirmRowDelete;

  /// Swaps the popup's whole column set on one field's value: the label of
  /// that field, and the replacement [fields] per value of it (Add Fabric
  /// shows knit-specific columns once Category is a knit one). A value
  /// with no entry — and any value of a field not named here — keeps
  /// [fields]. Values already typed survive the swap wherever the two
  /// column sets share a label.
  final String? variantField;
  final Map<String, List<AddRowField>>? fieldsByVariant;

  /// Whether the table and submit button take input. A popup that makes the
  /// user pick a mode in its [header] first (Add Revision Log) shows them
  /// faded and inert until then.
  final bool bodyEnabled;

  /// Whether the table shows a horizontal scrollbar under it. A popup
  /// whose columns are wider than it is (Add Revision Log's "Change
  /// Existing Item") sets this so the columns past its right edge can be
  /// scrolled to; the table itself already scrolls sideways either way.
  final bool horizontalScroll;

  /// Field labels which are displayed but cannot be changed. Used by the
  /// UNS query edit flow: existing values stay locked and only blank cells
  /// accept input.
  final Set<String> readOnlyLabels;

  /// Checks the rows before the popup submits.
  final AddRowsProblem? Function(List<Map<String, String>> rows)? validate;

  /// Whether ✕, Esc or a click outside asks before closing
  final bool confirmDiscard;

  const AddTableRowsDialog({
    super.key,
    required this.title,
    required this.fields,
    this.showActionsColumn = true,
    this.showRowComment = true,
    this.maxWidth = 1280,
    this.submitLabel = 'Add Now',
    this.header,
    this.onSubmit,
    this.initialRows,
    this.showAddRowButton = true,
    this.confirmRowDelete = false,
    this.variantField,
    this.fieldsByVariant,
    this.bodyEnabled = true,
    this.horizontalScroll = false,
    this.readOnlyLabels = const {},
    this.validate,
    this.confirmDiscard = false,
  });

  @override
  State<AddTableRowsDialog> createState() => _AddTableRowsDialogState();
}

typedef AddRowsProblem = ({Map<int, Set<String>> cells, String message});

class AddRowField {
  final String label;
  final String hintText;
  final List<String> options;
  final int flex;
  final double minWidth;
  final AddRowFieldKind kind;
  final bool numericOnly;
  final IconData? hintIcon;
  final String? hintIconAsset;

  /// Set on a dropdown built with [AddRowField.dependentDropdown]: the
  /// label of the field in the same row that picks this one's choices, and
  /// those choices keyed by that field's value.
  final String? dependsOn;
  final Map<String, List<String>>? optionsByParent;

  /// Set on a text or image field built with [autofillFrom]:
  /// the label of the dropdown in the same row that prefills this one, and
  /// the text to prefill keyed by that dropdown's value. Picking a value
  /// overwrites whatever this field holds (clearing it when the value has
  /// no entry), and the user is free to edit the result afterwards — it is
  /// a starting point, not a locked mirror.
  final String? autofillFrom;
  final Map<String, String>? autofillByParent;

  /// With [autofillFrom]: when true, a parent value [autofillByParent] has
  /// no entry for leaves this field as it is instead of clearing it — the
  /// map then only suggests (Cost Details' nominated Source and Developer
  /// Supplier, which a category without a nomination must not wipe).
  final bool autofillKeepsUnmapped;

  /// Set on a field built with [AddRowField.generated]: turns the row's
  /// other values (label -> value) into the text the read-only cell shows.
  final String Function(Map<String, String> row)? generate;

  /// Centres a text or generated cell's hint and text (Revision Log's
  /// reason, quantity, price and total columns).
  final bool centered;

  /// Set on a field built with [AddRowField.suggestedText]: the choices to
  /// suggest for it, worked out from the row's current values (label ->
  /// value) — Add Stitching Trim's Type follows its Category.
  final List<String> Function(Map<String, String> row)? suggestionsFor;

  /// On a dropdown: opens its list wide enough to show every option in
  /// full rather than cut to the cell's width.
  final bool fitMenuToOptions;

  /// On a dropdown: the text its open list shows for an option, when that
  /// should say more than the value it stores (Revision Log's USN lists
  /// "USN · Item · Section" but keeps the USN). Searching matches it too.
  final String Function(String option)? optionLabel;

  /// On a dropdown: shows a `+` beside it that calls this — to ask for a
  /// choice the list doesn't have yet (Add Stitching Trim's Category sends
  /// a request to the SAP team). [addRequestTooltip] labels the button.
  final FutureOr<void> Function()? onAddRequest;
  final String? addRequestTooltip;

  /// On a dropdown: its open menu shows a Clear button beside the search
  /// box while a value is selected (Add Fabric's Dye Type).
  final bool clearable;

  /// On a dropdown: a number box sits before it (Add Stitching Trim's Base
  /// Unit — "10" + "Meter"). The row's value for the field is both, as
  /// "10 Meter"; edit prefill splits it back.
  final bool withQuantity;

  /// Set on a text field built with [AddRowField.text]'s [open]: while
  /// [opensWhen] holds for the row, the cell is not typed in but tapped,
  /// and [open] shows a popup of its own — the Revision Log's "New Value"
  /// on a content change, which opens that section's own form. Whatever
  /// [open] returns becomes the cell's value (null leaves it as it was),
  /// and [openDisplay] turns that value into the text the cell shows.
  final Future<String?> Function(
    BuildContext context,
    Map<String, String> row,
    String value,
  )?
  open;
  final bool Function(Map<String, String> row)? opensWhen;
  final String Function(String value)? openDisplay;

  /// On an image field: its picture is shown but cannot be changed — the
  /// cell is filled from elsewhere (the Revision Log's "Image", which
  /// follows the USN picked beside it).
  final bool readOnly;
  final bool uniqueAcrossRows;

  const AddRowField.text({
    required this.label,
    required this.hintText,
    this.hintIcon,
    this.hintIconAsset,
    this.flex = 12,
    this.minWidth = 130,
    this.numericOnly = false,
    this.autofillFrom,
    this.autofillByParent,
    this.autofillKeepsUnmapped = false,
    this.centered = false,
    this.open,
    this.opensWhen,
    this.openDisplay,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       generate = null,
       suggestionsFor = null,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.text;

  /// A read-only cell whose text is worked out from the rest of the row as
  /// it is typed (Add Fabric's "Item Name"). Nothing is entered in it, so
  /// the row it submits holds an empty value for [label]; the caller builds
  /// the real value from the other fields, with the same [generate].
  const AddRowField.generated({
    required this.label,
    required this.hintText,
    required String Function(Map<String, String> row) this.generate,
    this.flex = 16,
    this.minWidth = 190,
    this.centered = false,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       hintIcon = null,
       hintIconAsset = null,
       autofillFrom = null,
       autofillByParent = null,
       autofillKeepsUnmapped = false,
       suggestionsFor = null,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.generated;

  const AddRowField.dropdown({
    required this.label,
    required this.hintText,
    required this.options,
    this.flex = 14,
    this.minWidth = 165,
    this.hintIcon = null,
    this.hintIconAsset = null,
    this.autofillFrom,
    this.autofillByParent,
    this.autofillKeepsUnmapped = false,
    this.fitMenuToOptions = false,
    this.onAddRequest,
    this.addRequestTooltip,
    this.clearable = false,
    this.withQuantity = false,
    this.uniqueAcrossRows = false,
    this.optionLabel,
  }) : dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       generate = null,
       centered = false,
       suggestionsFor = null,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       kind = AddRowFieldKind.dropdown;

  const AddRowField.date({
    required this.label,
    this.hintText = 'DD/MM/YY',
    this.flex = 12,
    this.minWidth = 160,
    this.hintIcon = null,
    this.hintIconAsset = null,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       autofillFrom = null,
       autofillByParent = null,
       autofillKeepsUnmapped = false,
       generate = null,
       centered = false,
       suggestionsFor = null,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.date;

  const AddRowField.currency({
    required this.label,
    required this.hintText,
    this.flex = 12,
    this.minWidth = 160,
    this.hintIcon = null,
    this.hintIconAsset = null,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       autofillFrom = null,
       autofillByParent = null,
       autofillKeepsUnmapped = false,
       generate = null,
       centered = false,
       suggestionsFor = null,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.currency;

  /// A dropdown whose choices come from [dependsOn]'s current value in the
  /// same row (e.g. Add Fabric's "Type", which follows "Category"). It
  /// stays empty until that field is set, and clears itself when it
  /// changes to a value its old choice doesn't belong to.
  const AddRowField.dependentDropdown({
    required this.label,
    required this.hintText,
    required this.dependsOn,
    required this.optionsByParent,
    this.flex = 14,
    this.minWidth = 165,
    this.hintIcon,
    this.hintIconAsset,
    this.fitMenuToOptions = false,
  }) : options = const [],
       optionLabel = null,
       autofillFrom = null,
       autofillByParent = null,
       autofillKeepsUnmapped = false,
       numericOnly = false,
       generate = null,
       centered = false,
       suggestionsFor = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.dropdown;

  /// A free-text cell that suggests choices as the user types (or, when it
  /// is empty, as soon as it is focused): [suggestionsFor] works them out
  /// from the rest of the row. Any text may be entered — a suggestion is a
  /// shortcut, not a limit — and the row submits whatever the cell holds,
  /// like a [AddRowField.text]. It may also be prefilled from a dropdown
  /// ([autofillFrom], as on [AddRowField.text]).
  const AddRowField.suggestedText({
    required this.label,
    required this.hintText,
    required List<String> Function(Map<String, String> row) this.suggestionsFor,
    this.flex = 14,
    this.minWidth = 165,
    this.autofillFrom,
    this.autofillByParent,
    this.autofillKeepsUnmapped = false,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       hintIcon = null,
       hintIconAsset = null,
       generate = null,
       centered = false,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       readOnly = false,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.suggested;

  /// An upload cell: the user picks an image, it is uploaded at once to
  /// backend2's item-image endpoint (which converts it to WebP), and the
  /// hosted URL becomes this field's value — so the popup still submits a
  /// plain `label -> String` row like every other field. Backs Add/Edit
  /// Fabric's "Upload Art Work" column; the cell shows the picked image as
  /// a thumbnail that opens full size on tap (see [showArtWorkPreview]).
  const AddRowField.image({
    required this.label,
    this.hintText = 'Upload image',
    this.flex = 10,
    this.minWidth = 120,
    this.hintIcon,
    this.hintIconAsset,
    this.autofillFrom,
    this.autofillByParent,
    this.autofillKeepsUnmapped = false,
    this.readOnly = false,
  }) : options = const [],
       dependsOn = null,
       optionsByParent = null,
       numericOnly = false,
       generate = null,
       centered = false,
       suggestionsFor = null,
       fitMenuToOptions = false,
       optionLabel = null,
       onAddRequest = null,
       addRequestTooltip = null,
       clearable = false,
       withQuantity = false,
       open = null,
       opensWhen = null,
       openDisplay = null,
       uniqueAcrossRows = false,
       kind = AddRowFieldKind.image;

  bool get isGenerated => kind == AddRowFieldKind.generated;
  bool get isDropdown => kind == AddRowFieldKind.dropdown;
  bool get isDate => kind == AddRowFieldKind.date;
  bool get isCurrency => kind == AddRowFieldKind.currency;
  bool get isImage => kind == AddRowFieldKind.image;
  bool get isSuggested => kind == AddRowFieldKind.suggested;
}

/// "Add <section>" popup opened from a [CollapsibleCard]'s leading `+`
/// button (e.g. "Operational Breakdown:", "Value Addition:"): a table of
/// [fields] where every cell is an input, one row per item being added.
/// Tapping "Add Now" (or the header's `+`) appends another blank row —
/// there's no separate submit step in the design this mirrors. An optional
/// [header] widget (e.g. the Revision Log popup's "Change Existing Item" /
/// "Add New Item" selection cards) renders between the title row and the
/// input table when provided; every other caller leaves it null and the
/// popup looks exactly as before.

class _AddTableRowsDialogState extends State<AddTableRowsDialog> {
  final List<List<TextEditingController?>> _textControllers = [];
  final List<List<String?>> _selectedValues = [];

  /// The column set in use — [AddTableRowsDialog.fields], or the variant
  /// the controlling field's current value selects.
  late List<AddRowField> _fields;

  @override
  void initState() {
    super.initState();
    final initialRows = widget.initialRows;
    // An edit popup opens on rows that may already hold a variant value.
    _fields = _fieldsForVariant(
      initialRows == null || initialRows.isEmpty
          ? null
          : initialRows.first[widget.variantField ?? ''],
    );
    if (initialRows == null || initialRows.isEmpty) {
      _addRow();
    } else {
      for (final row in initialRows) {
        _addValues(row);
      }
    }
    _untouchedRows = _currentRows();
  }

  /// The rows as the popup opened, which [_hasEdits] compares against.
  List<Map<String, String>> _untouchedRows = const [];

  /// Set once Save has found a problem: from then on the cells
  /// [AddTableRowsDialog.validate] objects to are outlined, following
  /// the values as they are fixed.
  bool _showProblems = false;

  /// Whether anything has been entered, picked or removed since the popup
  /// opened.
  bool get _hasEdits {
    final rows = _currentRows();
    if (rows.length != _untouchedRows.length) return true;
    for (var r = 0; r < rows.length; r++) {
      if (!mapEquals(rows[r], _untouchedRows[r])) return true;
    }
    return false;
  }

  /// What [AddTableRowsDialog.validate] finds in the rows as they stand.
  AddRowsProblem? _problem() => widget.validate?.call([
    for (final row in _currentRows())
      {for (final e in row.entries) e.key: e.value.trim()},
  ]);

  /// Every text controller in the table, so the outlines and message
  /// follow typing as well as picks.
  Listenable get _allControllers => Listenable.merge([
    for (final row in _textControllers)
      for (final c in row) ?c,
  ]);

  /// [cell] outlined while [AddTableRowsDialog.validate] objects to it.
  Widget _flagged(int r, int i, Widget cell) {
    if (!_showProblems) return cell;
    return ListenableBuilder(
      listenable: _allControllers,
      child: cell,
      builder: (context, child) {
        final bad = _problem()?.cells[r]?.contains(_fields[i].label) ?? false;
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: bad ? _problemColor : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: child,
        );
      },
    );
  }

  static const Color _problemColor = Color(0xFFE53935);

  /// Closes the popup — after asking, when [AddTableRowsDialog.confirmDiscard]
  /// is set and something has been entered.
  Future<void> _close() async {
    if (!widget.confirmDiscard || !_hasEdits) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showConfirmationPopup(
      context,
      message: 'Discard the entries you have made?',
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  /// "10 Meter" -> ("10", "Meter"); a value with no leading number is all
  /// unit. For a [AddRowField.withQuantity] field.
  static (String, String) _splitQuantity(String value) {
    final m = RegExp(r'^\s*(\d+(?:\.\d+)?)\s*(.*)$').firstMatch(value);
    return m == null ? ('', value.trim()) : (m.group(1)!, m.group(2)!.trim());
  }

  /// One more row's controllers and picks, filled from [row] (label ->
  /// value).
  void _addValues(Map<String, String> row) {
    _textControllers.add([
      for (final field in _fields)
        field.withQuantity
            ? TextEditingController(
                text: _splitQuantity(row[field.label] ?? '').$1,
              )
            : field.isDropdown
            ? null
            : TextEditingController(text: row[field.label] ?? ''),
    ]);
    _selectedValues.add([
      for (final field in _fields)
        field.isDropdown && (row[field.label] ?? '').isNotEmpty
            ? (field.withQuantity
                  ? _splitQuantity(row[field.label]!).$2
                  : row[field.label])
            : null,
    ]);
  }

  /// Row [r], column [i]'s value: a dropdown's pick, or — with a quantity
  /// box — "quantity unit"; otherwise the text.
  String _valueAt(int r, int i) {
    final field = _fields[i];
    if (!field.isDropdown) return _textControllers[r][i]!.text;
    final unit = _selectedValues[r][i] ?? '';
    if (!field.withQuantity) return unit;
    // The number box only shows once a unit is picked.
    if (unit.isEmpty) return '';
    final qty = _textControllers[r][i]!.text.trim();
    return [qty, unit].where((p) => p.isNotEmpty).join(' ');
  }

  List<AddRowField> _fieldsForVariant(String? value) {
    if (widget.variantField == null || value == null || value.isEmpty) {
      return widget.fields;
    }
    return widget.fieldsByVariant?[value] ?? widget.fields;
  }

  /// Rebuilds every row against the column set [value] selects, carrying
  /// the values across by label. Called when the controlling field changes.
  void _applyVariant(String? value) {
    final next = _fieldsForVariant(value);
    if (identical(next, _fields)) return;
    final rows = _currentRows();
    for (final row in _textControllers) {
      for (final c in row) {
        c?.dispose();
      }
    }
    _textControllers.clear();
    _selectedValues.clear();
    _fields = next;
    rows.forEach(_addValues);
  }

  /// Every row as label -> value, blanks included.
  List<Map<String, String>> _currentRows() => [
    for (var r = 0; r < _textControllers.length; r++)
      {
        for (var i = 0; i < _fields.length; i++)
          _fields[i].label: _valueAt(r, i),
      },
  ];

  @override
  void dispose() {
    for (final row in _textControllers) {
      for (final c in row) {
        c?.dispose();
      }
    }
    super.dispose();
  }

  void _addRow() {
    setState(() {
      _textControllers.add([
        for (final field in _fields)
          field.isDropdown && !field.withQuantity
              ? null
              : TextEditingController(),
      ]);
      _selectedValues.add(List<String?>.filled(_fields.length, null));
    });
  }

  void _submit() {
    final rows = <Map<String, String>>[];
    for (var r = 0; r < _textControllers.length; r++) {
      final row = <String, String>{
        for (var i = 0; i < _fields.length; i++)
          _fields[i].label: _valueAt(r, i).trim(),
      };
      if (row.values.any((v) => v.isNotEmpty)) rows.add(row);
    }
    // Something to fix: stay open on what was entered, with the cells
    // that need it outlined.
    final problem = _problem();
    if (problem != null) {
      setState(() => _showProblems = true);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(problem.message),
            duration: const Duration(seconds: 2),
          ),
        );
      return;
    }
    Navigator.of(context).pop();
    widget.onSubmit!(rows);
  }

  Future<void> _confirmRemoveRow(int index) async {
    if (widget.confirmRowDelete) {
      final confirmed = await showConfirmationPopup(
        context,
        message: 'Are you sure you want to delete this row?',
      );
      if (confirmed != true || !mounted) return;
    }
    _removeRow(index);
  }

  void _removeRow(int index) {
    setState(() {
      for (final c in _textControllers[index]) {
        c?.dispose();
      }
      _textControllers.removeAt(index);
      _selectedValues.removeAt(index);
    });
  }

  // ── Laptop-aware column scaling ─────────────────────────────────
  List<ForecastTableColumn> _columnsFor(bool isLaptop) {
    ForecastTableColumn scale(ForecastTableColumn c) {
      if (!isLaptop) return c;
      return ForecastTableColumn(
        label: c.label,
        flex: c.flex,
        minWidth: (c.minWidth * 0.7).clamp(40.0, double.infinity),
      );
    }

    return [
      scale(const ForecastTableColumn(label: 'SL', flex: 4, minWidth: 40)),
      for (final field in _fields)
        scale(
          ForecastTableColumn(
            label: field.label,
            flex: field.flex,
            minWidth: field.minWidth,
          ),
        ),
      if (widget.showActionsColumn)
        scale(
          const ForecastTableColumn(label: 'Action', flex: 6, minWidth: 76),
        ),
    ];
  }

  /// A field's choices in row [r] — a dependent dropdown's follow whatever
  /// its controlling field currently holds, and are empty until it is set.
  List<String> _optionsAt(int r, int i) {
    final field = _fields[i];
    final parentLabel = field.dependsOn;
    if (field.uniqueAcrossRows) {
      return [
        for (final option in field.options)
          if (!_takenElsewhere(r, i).contains(option)) option,
      ];
    }
    if (parentLabel == null) return field.options;
    final parent = _fields.indexWhere((f) => f.label == parentLabel);
    if (parent < 0) return field.options;
    final parentValue = _fields[parent].isDropdown
        ? _selectedValues[r][parent]
        : _textControllers[r][parent]?.text;
    if (parentValue == null || parentValue.isEmpty) return const [];
    return field.optionsByParent?[parentValue] ?? const [];
  }

  /// Column [i]'s values picked in every row but [r] — what a
  /// [AddRowField.uniqueAcrossRows] dropdown hides in row [r].
  Set<String> _takenElsewhere(int r, int i) => {
    for (var o = 0; o < _selectedValues.length; o++)
      if (o != r && _selectedValues[o][i] != null) _selectedValues[o][i]!,
  };

  /// Drops the value of every dropdown that follows field [i] once that
  /// field changes, so a stale child choice can't be submitted. A cleared
  /// child is followed down in turn — Add Stitching Trim's Construction
  /// follows Type, which follows Category.
  void _clearDependentsOf(int r, int i) {
    final changed = _fields[i].label;
    for (var c = 0; c < _fields.length; c++) {
      if (_fields[c].dependsOn != changed) continue;
      final value = _selectedValues[r][c];
      if (value != null && !_optionsAt(r, c).contains(value)) {
        _selectedValues[r][c] = null;
        _clearDependentsOf(r, c);
      }
    }
  }

  void _applyAutofillOf(int r, int i, String? value) {
    final changed = _fields[i].label;
    for (var c = 0; c < _fields.length; c++) {
      final field = _fields[c];
      if (field.autofillFrom != changed) continue;
      if (field.autofillKeepsUnmapped &&
          (value == null || field.autofillByParent?[value] == null)) {
        continue;
      }
      if (field.isDropdown) {
        final mapped = value == null ? null : field.autofillByParent?[value];
        _selectedValues[r][c] = mapped == null || mapped.isEmpty
            ? null
            : mapped;
        continue;
      }
      final controller = _textControllers[r][c];
      if (controller == null) continue;
      controller.text = value == null
          ? ''
          : field.autofillByParent?[value] ?? '';
    }
  }

  /// [select] with [field]'s number box before it, when it has one
  /// ([AddRowField.withQuantity]): "10 | Meter".
  Widget _withQuantity(AddRowField field, int r, int i, Widget select) {
    // Until a unit is picked it is just the dropdown.
    if (!field.withQuantity || _selectedValues[r][i] == null) return select;
    return Row(
      children: [
        Expanded(
          flex: 9,
          child: Container(
            decoration: const BoxDecoration(
              // Thin, in the divider's colour.
              border: Border(
                bottom: BorderSide(color: Color(0xFFD1D5DB), width: 0.5),
              ),
            ),
            child: TableTextField(
              hintText: 'Enter value',
              controller: _textControllers[r][i],
              numericOnly: true,
              centered: true,
            ),
          ),
        ),
        // Vertical divider between the number and the unit.
        Container(
          width: 1,
          height: 24,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          color: const Color(0xFFD1D5DB),
        ),
        Expanded(flex: 11, child: select),
      ],
    );
  }

  /// [cell] with [field]'s `+` beside it, when it has one
  /// ([AddRowField.onAddRequest]).
  Widget _withAddRequest(
    AddRowField field,
    bool isLaptop,
    Widget cell, {
    required int row,
    required int column,
  }) {
    final onAdd = field.onAddRequest;
    if (onAdd == null) return cell;
    return Row(
      children: [
        Expanded(child: cell),
        IconButton(
          onPressed: () async {
            final before = field.options.length;
            await Future<void>.sync(onAdd);
            if (!mounted) return;
            // The callback may have added to the field's options; a new
            // one is picked in the row it was added from.
            setState(() {
              if (field.options.length > before) {
                _selectedValues[row][column] = field.options.last;
              }
            });
          },
          tooltip: field.addRequestTooltip,
          icon: const Icon(Icons.add_circle_outline),
          iconSize: isLaptop ? 16 : 20,
          color: AppColors.primary,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: BoxConstraints.tightFor(
            width: isLaptop ? 24 : 32,
            height: isLaptop ? 24 : 32,
          ),
        ),
      ],
    );
  }

  List<List<Widget>> _rowsFor(bool isLaptop) => [
    for (var r = 0; r < _textControllers.length; r++)
      [
        Text('${r + 1}'),
        for (var i = 0; i < _fields.length; i++)
          _flagged(
            r,
            i,
            widget.readOnlyLabels.contains(_fields[i].label)
                ? Container(
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      _currentRows()[r][_fields[i].label] ?? '',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.tableData.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                : _fields[i].isDropdown
                ? _withAddRequest(
                    _fields[i],
                    isLaptop,
                    row: r,
                    column: i,
                    _withQuantity(
                      _fields[i],
                      r,
                      i,
                      // A unique dropdown says which of its values are hidden
                      // here because another row already picked them.
                      Tooltip(
                        message:
                            _fields[i].uniqueAcrossRows &&
                                _takenElsewhere(r, i).isNotEmpty
                            ? 'Already picked in another row: '
                                  '${_takenElsewhere(r, i).join(', ')}'
                            : '',
                        child: TableSelectField(
                          hintText: _fields[i].hintText,
                          value: _selectedValues[r][i],
                          options: _optionsAt(r, i),
                          // A dependent dropdown's list runs long (Add Fabric's
                          // Type has dozens per category), so it opens as a short
                          // scrolling box instead of a full-height menu.
                          menuMaxHeight: _fields[i].dependsOn == null
                              ? null
                              : 220,
                          searchable: true,
                          fitMenuToOptions: _fields[i].fitMenuToOptions,
                          optionLabel: _fields[i].optionLabel,
                          // Every menu sits below the cell's bottom line; one with
                          // a `+` beside it also spans that button.
                          menuExtraWidth: _fields[i].onAddRequest != null
                              ? (isLaptop ? 24 : 32)
                              : 0,
                          menuExtraDrop: 16,
                          // With its number box showing, the arrow hugs the unit.
                          arrowNextToLabel:
                              _fields[i].withQuantity &&
                              _selectedValues[r][i] != null,
                          // Every dropdown can be emptied again once it has a value.
                          onCleared: () => setState(() {
                            _selectedValues[r][i] = null;
                            _textControllers[r][i]?.clear();
                            _clearDependentsOf(r, i);
                            if (_fields[i].label == widget.variantField) {
                              _applyVariant(null);
                            }
                          }),
                          onSelected: (value) => setState(() {
                            _selectedValues[r][i] = value;
                            _clearDependentsOf(r, i);
                            _applyAutofillOf(r, i, value);
                            if (_fields[i].label == widget.variantField) {
                              _applyVariant(value);
                            }
                          }),
                        ),
                      ),
                    ),
                  )
                : _fields[i].isSuggested
                // Worked out when the suggestions open, so they follow the
                // row's other values as they are at that moment.
                ? _AddRowSuggestedCell(
                    hintText: _fields[i].hintText,
                    controller: _textControllers[r][i]!,
                    suggestions: () =>
                        _fields[i].suggestionsFor!(_currentRows()[r]),
                  )
                : _fields[i].isImage
                // An image field keeps its value — the uploaded URL — in the
                // same text controller every other non-dropdown field uses,
                // so _currentRows/_submit need no special case for it.
                ? _AddRowImageCell(
                    hintText: _fields[i].hintText,
                    value: _textControllers[r][i]!.text,
                    isLaptop: isLaptop,
                    readOnly: _fields[i].readOnly,
                    onChanged: (url) =>
                        setState(() => _textControllers[r][i]!.text = url),
                  )
                : _fields[i].open != null &&
                      (_fields[i].opensWhen?.call(_currentRows()[r]) ?? true)
                // A cell opened rather than typed in — its popup's result is
                // kept in the same controller every other text cell uses.
                ? _AddRowOpenerCell(
                    hintText: _fields[i].hintText,
                    value: _textControllers[r][i]!.text,
                    display: _fields[i].openDisplay,
                    isLaptop: isLaptop,
                    centered: _fields[i].centered,
                    onTap: () async {
                      final field = _fields[i];
                      final value = await field.open!(
                        context,
                        _currentRows()[r],
                        _textControllers[r][i]!.text,
                      );
                      if (value == null || !mounted) return;
                      setState(() => _textControllers[r][i]!.text = value);
                    },
                  )
                : _fields[i].isGenerated
                // Re-worked on every keystroke in the row (the controllers'
                // listenable) and on every dropdown pick (setState above).
                ? ListenableBuilder(
                    listenable: Listenable.merge([
                      for (final c in _textControllers[r]) ?c,
                    ]),
                    builder: (context, _) => _AddRowGeneratedCell(
                      hintText: _fields[i].hintText,
                      text: _fields[i].generate!(_currentRows()[r]),
                      isLaptop: isLaptop,
                      centered: _fields[i].centered,
                    ),
                  )
                : TableTextField(
                    hintText: _fields[i].hintText,
                    controller: _textControllers[r][i],
                    numericOnly: _fields[i].numericOnly,
                    centered: _fields[i].centered,
                  ),
          ),
        if (widget.showActionsColumn)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.showRowComment) ...[
                FeedbackDotIcon(size: isLaptop ? 13 : 16),
                SizedBox(width: isLaptop ? 6 : 10),
              ],
              DeleteIconButton(
                size: isLaptop ? 15 : 18,
                onTap: _textControllers.length > 1
                    ? () => _confirmRemoveRow(r)
                    : null,
              ),
            ],
          ),
      ],
  ];

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ── Laptop-aware popup chrome ────────────────────────────────
    final insetPadding = isLaptop ? 12.0 : 24.0;
    final popupPadding = isLaptop ? 16.0 : 24.0;
    final titleFont = isLaptop ? 14.0 : 18.0;
    final titleAddButtonSize = isLaptop ? 18.0 : 22.0;
    final closeIconSize = isLaptop ? 16.0 : 20.0;
    final headerGap = isLaptop ? 12.0 : 16.0;
    final tableGap = isLaptop ? 14.0 : 20.0;

    // Submit button — সব non-nullable explicit
    final submitFontSize = isLaptop ? 12.0 : 16.0;
    final submitWidth = isLaptop
        ? 110.0
        : 155.0; // 155 = PrimaryButton.addNow width
    final submitHeight = isLaptop ? 37.0 : 46.0; // 46 = default
    final submitRadius = isLaptop ? 4.0 : 6.0; // 6 = default
    final submitPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
        : const EdgeInsets.symmetric(horizontal: 20, vertical: 13.5);

    // Table — non-nullable explicit
    final tableRowHeight = isLaptop ? 34.0 : 44.0; // 44 = default row height
    final tableCellPadding = isLaptop
        ? const EdgeInsets.symmetric(horizontal: 4, vertical: 5)
        : const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 4);

    final screenWidth = MediaQuery.sizeOf(context).width;
    final effectiveMaxWidth = isLaptop
        ? ((widget.maxWidth > 1280 ? widget.maxWidth : 1200.0).clamp(
            0.0,
            screenWidth - 24,
          ))
        : widget.maxWidth;

    final dialog = Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: EdgeInsets.all(insetPadding),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: effectiveMaxWidth),
        child: Container(
          padding: EdgeInsets.all(popupPadding),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    widget.title,
                    style: AppTextStyles.pageTitle.copyWith(
                      fontSize: titleFont,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (widget.showAddRowButton) ...[
                    SizedBox(width: isLaptop ? 8 : 10),
                    SmallAddCircleButton(
                      onTap: _addRow,
                      size: titleAddButtonSize,
                    ),
                  ],
                  const Spacer(),
                  InkWell(
                    onTap: _close,
                    child: Icon(
                      Icons.close,
                      size: closeIconSize,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              if (widget.header != null) ...[
                SizedBox(height: headerGap),
                widget.header!,
              ],
              SizedBox(height: tableGap),
              IgnorePointer(
                ignoring: !widget.bodyEnabled,
                child: Opacity(
                  opacity: widget.bodyEnabled ? 1 : 0.5,
                  child: ForecastTableWidget(
                    columns: _columnsFor(isLaptop),
                    rows: _rowsFor(isLaptop),
                    dataRowHeight: tableRowHeight,
                    dataCellPadding: tableCellPadding,
                    enableHorizontalScroll: widget.horizontalScroll,
                    // Every cell here is an input, so there is no table
                    // text to select — a mouse drag anywhere off the
                    // inputs scrolls a popup wider than its columns.
                    enableTextSelection: false,
                  ),
                ),
              ),
              SizedBox(height: tableGap),
              if (_showProblems)
                ListenableBuilder(
                  listenable: _allControllers,
                  builder: (context, _) {
                    final problem = _problem();
                    if (problem == null) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        problem.message,
                        textAlign: TextAlign.center,
                        style: AppTextStyles.tableData.copyWith(
                          color: _problemColor,
                        ),
                      ),
                    );
                  },
                ),
              Center(
                child: IgnorePointer(
                  ignoring: !widget.bodyEnabled,
                  // Faded like the table while it is inert, so it reads
                  // as inactive rather than broken.
                  child: Opacity(
                    opacity: widget.bodyEnabled ? 1 : 0.5,
                    child: PrimaryButton(
                      label: widget.submitLabel,
                      onPressed: widget.onSubmit == null ? _addRow : _submit,
                      fontSize: submitFontSize,
                      fontWeight: FontWeight.w500,
                      width: submitWidth,
                      height: submitHeight,
                      borderRadius: submitRadius,
                      padding: submitPadding,
                      expandForText: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!widget.confirmDiscard) return dialog;
    // Esc and a click outside close the popup through the route, so they
    // ask first too.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: dialog,
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ForecastTableColumn (unchanged)
// ═══════════════════════════════════════════════════════════════════
class ForecastTableColumn {
  final TextAlign headerAlign;
  final String label;
  final int flex;
  final double minWidth;

  const ForecastTableColumn({
    this.headerAlign = TextAlign.center,
    required this.label,
    this.flex = 1,
    this.minWidth = 80,
  });
}

// ═══════════════════════════════════════════════════════════════════
// ForecastTableWidget — DESKTOP ORIGINAL
// ═══════════════════════════════════════════════════════════════════
class ForecastTableWidget extends StatelessWidget {
  final bool enableTextSelection;
  final List<ForecastTableColumn> columns;
  final List<List<Widget>> rows;
  final ForecastTableColumn? actionColumn;
  final List<Widget>? rowActions;
  final List<Color?>? rowBackgrounds;

  /// Stable row identities for tables whose rows can be reordered.
  final List<Key>? rowKeys;
  final void Function(int index)? onRowTap;

  final bool showOuterBorder;
  final bool continuousColumnDividers;
  final bool showBorder;
  final bool showLeftBorder;
  final bool showRightBorder;
  final bool showTopBorder;
  final bool showBottomBorder;

  final double borderRadius;
  final Color borderColor;

  final double? rowDividerWidth;
  final Color? rowDividerColor;
  final TextStyle? headerTextStyle;
  final bool pinHeader;
  final double? dataRowHeight;
  final EdgeInsetsGeometry dataCellPadding;
  final double horizontalPadding;

  final Map<int, List<String>>? filterValues;
  final Map<int, Set<String>>? activeFilters;

  final void Function(int columnIndex, Set<String> values)? onFilterApply;
  final void Function(int columnIndex)? onFilterClear;
  final void Function(int columnIndex, bool ascending)? onSort;
  final List<String?>? groupLabels;
  final double groupedHeaderHeightAdjustment;
  final double? groupedMainHeaderHeight;
  final double? groupedSubheaderHeight;

  final bool showRequiredMarker;

  // Optional header overrides (null = keep the old look).
  final double? headerHeight; // total height incl. the bottom border
  final Color? headerBackgroundColor;
  final Color? headerBottomBorderColor;
  final double? headerEdgePadding; // left of first / right of last column
  final double? headerTopRadius;

  // Header labels use SelectableOverflowText (for tables that turn the
  // table-wide selection off and select per cell instead).
  final bool selectableHeader;
  final bool Function(int index)? rowDividerBuilder;

  // Only tables that explicitly enable this will stretch to available width.
  final bool expandToAvailableWidth;

  // Only tables that explicitly enable this will show a horizontal scrollbar.
  final bool enableHorizontalScroll;

  const ForecastTableWidget({
    super.key,
    this.enableTextSelection = true,
    required this.columns,
    required this.rows,
    this.actionColumn,
    this.rowActions,
    this.rowBackgrounds,
    this.rowKeys,
    this.onRowTap,
    this.showOuterBorder = true,
    this.continuousColumnDividers = false,
    this.showBorder = true,
    this.showLeftBorder = true,
    this.showRightBorder = true,
    this.showTopBorder = true,
    this.showBottomBorder = true,
    this.borderRadius = 8,
    this.borderColor = AppColors.border,
    this.rowDividerWidth,
    this.rowDividerColor,
    this.headerTextStyle,
    this.pinHeader = false,
    this.dataRowHeight,
    this.showRequiredMarker = false,
    this.selectableHeader = false,
    this.dataCellPadding = const EdgeInsets.only(
      top: 10,
      right: 4,
      bottom: 10,
      left: 4,
    ),
    this.horizontalPadding = 0,
    this.filterValues,
    this.activeFilters,
    this.onFilterApply,
    this.onFilterClear,
    this.onSort,
    this.groupLabels,
    this.groupedHeaderHeightAdjustment = 0,
    this.groupedMainHeaderHeight,
    this.groupedSubheaderHeight,
    this.headerHeight,
    this.headerBackgroundColor,
    this.headerBottomBorderColor,
    this.headerEdgePadding,
    this.headerTopRadius,
    this.rowDividerBuilder,
    this.expandToAvailableWidth = false,
    this.enableHorizontalScroll = false,
  });

  List<ForecastTableColumn> get _visibleColumns => [...columns, ?actionColumn];

  Widget _selection({required Widget child}) => enableTextSelection
      ? _ClearOnOutsideTap(child: child)
      : SelectionContainer.disabled(child: child);

  List<List<Widget>> get _visibleRows => [
    for (var i = 0; i < rows.length; i++)
      [
        ...rows[i],
        if (actionColumn != null)
          i < (rowActions?.length ?? 0)
              ? rowActions![i]
              : const SizedBox.shrink(),
      ],
  ];

  double get _totalMinWidth =>
      _visibleColumns.fold(0, (sum, c) => sum + c.minWidth);

  int get _totalFlex => _visibleColumns.fold(0, (sum, c) => sum + c.flex);

  bool _fitsFlex(double availableWidth) {
    final totalFlex = _totalFlex;

    if (totalFlex == 0) {
      return false;
    }

    for (final col in _visibleColumns) {
      final flexWidth = availableWidth * col.flex / totalFlex;

      if (flexWidth < col.minWidth) {
        return false;
      }
    }

    return true;
  }

  Widget _horizontalScroll({required Widget child, required double width}) =>
      _HorizontalScrollArea(
        width: width,
        showScrollbar: enableHorizontalScroll,
        dragOffText: enableTextSelection,
        child: child,
      );

  /// "Clear all" through the page's own [onFilterClear], one call per
  /// active column; null when the page gave no [onFilterClear].
  VoidCallback? get _clearAllFilters {
    final clear = onFilterClear;
    final active = activeFilters;
    if (clear == null || active == null) return null;
    return () {
      for (final column in [...active.keys]) {
        clear(column);
      }
    };
  }

  @override
  Widget build(BuildContext context) {
    // The page's active column filters, as chips above the table: ✕ and
    // "Clear all" go through the page's own [onFilterClear].
    final clear = onFilterClear;
    final active = activeFilters;
    final clearAll = _clearAllFilters;
    final chips = clear == null || active == null || clearAll == null
        ? null
        : TableFilterChips.orNull(
            columnLabels: [for (final c in columns) c.label],
            activeFilters: active,
            onRemove: clear,
            onClearAll: clearAll,
          );
    final grid = _buildGrid();
    if (chips == null) return grid;
    // A pinned table fills the space it is given; otherwise it hugs its rows.
    return Column(
      mainAxisSize: pinHeader ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        chips,
        if (pinHeader) Expanded(child: grid) else grid,
      ],
    );
  }

  Widget _buildGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalInset = horizontalPadding * 2;

        final availableWidth = constraints.maxWidth > horizontalInset
            ? constraints.maxWidth - horizontalInset
            : 0.0;

        final fitsFlex =
            expandToAvailableWidth || availableWidth >= _totalMinWidth
            ? true
            : _fitsFlex(availableWidth);

        final fixedTableWidth = _totalMinWidth + horizontalInset;

        final visibleColumns = _visibleColumns;
        final visibleRows = _visibleRows;

        final header = _ForecastHeaderRow(
          columns: visibleColumns,
          fitsFlex: fitsFlex,
          showFirstColumnLeftBorder: showLeftBorder,
          headerTextStyle: headerTextStyle,
          borderColor: borderColor,
          horizontalPadding: horizontalPadding,
          filterValues: filterValues,
          activeFilters: activeFilters,
          onFilterApply: onFilterApply,
          onFilterClear: onFilterClear,
          onSort: onSort,
          groupLabels: groupLabels,
          groupedHeaderHeightAdjustment: groupedHeaderHeightAdjustment,
          groupedMainHeaderHeight: groupedMainHeaderHeight,
          groupedSubheaderHeight: groupedSubheaderHeight,
          showRequiredMarker: showRequiredMarker,
          selectableHeader: selectableHeader,
          headerHeight: headerHeight,
          headerBackgroundColor: headerBackgroundColor,
          headerBottomBorderColor: headerBottomBorderColor,
          headerEdgePadding: headerEdgePadding,
          headerTopRadius: headerTopRadius,
        );

        final dataRows = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The page's column filters left nothing: the header stays,
            // with why.
            if (visibleRows.isEmpty && (activeFilters?.isNotEmpty ?? false))
              TableEmptyFilterMessage(onClearAll: _clearAllFilters),
            for (var i = 0; i < visibleRows.length; i++)
              _ForecastDataRow(
                key: rowKeys != null && i < rowKeys!.length
                    ? rowKeys![i]
                    : null,
                columns: visibleColumns,
                cells: visibleRows[i],
                fitsFlex: fitsFlex,
                showOuterBorder: showOuterBorder,
                backgroundColor:
                    rowBackgrounds != null && i < rowBackgrounds!.length
                    ? rowBackgrounds![i]
                    : null,
                onTap: onRowTap == null ? null : () => onRowTap!(i),
                showFirstColumnLeftBorder: showLeftBorder,
                showBottomBorder: rowDividerBuilder != null
                    ? rowDividerBuilder!(i)
                    : (showBottomBorder || i != visibleRows.length - 1),
                dividerColor: rowDividerColor ?? borderColor,
                dividerWidth: rowDividerWidth ?? 1,
                cellHeight: dataRowHeight,
                cellPadding: dataCellPadding,
                cellBorderColor: borderColor,
                horizontalPadding: horizontalPadding,
              ),
          ],
        );

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [header, dataRows],
        );

        final tableContent = continuousColumnDividers
            ? CustomPaint(
                foregroundPainter: _ContinuousColumnDividerPainter(
                  columns: visibleColumns,
                  fitsFlex: fitsFlex,
                  color: borderColor,
                ),
                child: table,
              )
            : table;

        final Widget content;

        if (pinHeader) {
          Widget pinnedTable = SizedBox(
            width: fitsFlex ? constraints.maxWidth : fixedTableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                Expanded(child: SingleChildScrollView(child: dataRows)),
              ],
            ),
          );

          if (continuousColumnDividers) {
            pinnedTable = CustomPaint(
              foregroundPainter: _ContinuousColumnDividerPainter(
                columns: visibleColumns,
                fitsFlex: fitsFlex,
                color: borderColor,
              ),
              child: pinnedTable,
            );
          }

          content = _selection(
            child: fitsFlex
                ? pinnedTable
                : _horizontalScroll(width: fixedTableWidth, child: pinnedTable),
          );
        } else {
          content = _selection(
            child: fitsFlex
                ? tableContent
                : _horizontalScroll(
                    width: fixedTableWidth,
                    child: tableContent,
                  ),
          );
        }

        if (!showOuterBorder) {
          return content;
        }

        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border(
              top: showBorder && showTopBorder
                  ? BorderSide(color: borderColor)
                  : BorderSide.none,
              left: showBorder && showLeftBorder
                  ? BorderSide(color: borderColor)
                  : BorderSide.none,
              right: showBorder && showRightBorder
                  ? BorderSide(color: borderColor)
                  : BorderSide.none,
              bottom: showBorder && showBottomBorder
                  ? BorderSide(color: borderColor)
                  : BorderSide.none,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius),
            child: content,
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// _ContinuousColumnDividerPainter (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _ContinuousColumnDividerPainter extends CustomPainter {
  final List<ForecastTableColumn> columns;
  final bool fitsFlex;
  final Color color;

  const _ContinuousColumnDividerPainter({
    required this.columns,
    required this.fitsFlex,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (columns.length <= 1) return;

    final paint = Paint()
      ..color = color
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    double x = 0;

    if (fitsFlex) {
      final totalFlex = columns.fold<int>(
        0,
        (sum, column) => sum + column.flex,
      );

      for (int i = 0; i < columns.length - 1; i++) {
        x += size.width * columns[i].flex / totalFlex;

        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    } else {
      for (int i = 0; i < columns.length - 1; i++) {
        x += columns[i].minWidth;

        canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ContinuousColumnDividerPainter oldDelegate) {
    return oldDelegate.columns != columns ||
        oldDelegate.fitsFlex != fitsFlex ||
        oldDelegate.color != color;
  }
}

// ═══════════════════════════════════════════════════════════════════
// ProjectionTableWidget (unchanged)
// ═══════════════════════════════════════════════════════════════════
class ProjectionTableWidget extends ForecastTableWidget {
  const ProjectionTableWidget({
    super.key,
    required super.columns,
    required super.rows,
    super.rowBackgrounds,
    super.onRowTap,
    super.showOuterBorder,
    super.pinHeader,
    super.horizontalPadding,
    super.showLeftBorder,
  });
}

// ═══════════════════════════════════════════════════════════════════
// _forecastColumnSlot (unchanged)
// ═══════════════════════════════════════════════════════════════════
Widget _forecastColumnSlot(
  ForecastTableColumn column,
  bool fitsFlex,
  Widget child,
) {
  return fitsFlex
      ? Expanded(flex: column.flex, child: child)
      : SizedBox(width: column.minWidth, child: child);
}

// ═══════════════════════════════════════════════════════════════════
// _ForecastHeaderRow — laptop aware
// ═══════════════════════════════════════════════════════════════════
class _ForecastHeaderRow extends StatelessWidget {
  final List<ForecastTableColumn> columns;
  final bool fitsFlex;
  final bool showFirstColumnLeftBorder;
  final TextStyle? headerTextStyle;
  final Color borderColor;
  final double horizontalPadding;
  final Map<int, List<String>>? filterValues;
  final Map<int, Set<String>>? activeFilters;
  final void Function(int columnIndex, Set<String> values)? onFilterApply;
  final void Function(int columnIndex)? onFilterClear;
  final void Function(int columnIndex, bool ascending)? onSort;
  final List<String?>? groupLabels;
  final double groupedHeaderHeightAdjustment;
  final double? groupedMainHeaderHeight;
  final double? groupedSubheaderHeight;
  final bool showRequiredMarker;
  final bool selectableHeader;
  final double? headerHeight;
  final Color? headerBackgroundColor;
  final Color? headerBottomBorderColor;
  final double? headerEdgePadding;
  final double? headerTopRadius;

  const _ForecastHeaderRow({
    required this.columns,
    required this.fitsFlex,
    required this.showFirstColumnLeftBorder,
    required this.headerTextStyle,
    required this.borderColor,
    this.horizontalPadding = 0,
    this.filterValues,
    this.activeFilters,
    this.onFilterApply,
    this.onFilterClear,
    this.onSort,
    this.groupLabels,
    this.groupedHeaderHeightAdjustment = 0,
    this.groupedMainHeaderHeight,
    this.groupedSubheaderHeight,
    this.showRequiredMarker = false,
    this.selectableHeader = false,
    this.headerHeight,
    this.headerBackgroundColor,
    this.headerBottomBorderColor,
    this.headerEdgePadding,
    this.headerTopRadius,
  });

  Widget _buildHeaderLabel(
    BuildContext context,
    String label, {
    TextAlign textAlign = TextAlign.center,
  }) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final baseStyle = (headerTextStyle ?? AppTextStyles.tableHeader).copyWith(
      fontSize: headerTextStyle != null
          ? headerTextStyle!.fontSize
          : (isLaptop ? 10 : 14),
      fontWeight: headerTextStyle?.fontWeight ?? FontWeight.w600,
      height: 1.2,
      letterSpacing: 0,
      color: headerTextStyle?.color ?? const Color(0xFF3E3E3E),
    );

    final hasExplicitBreak = label.contains('\n');
    final lineCount = hasExplicitBreak ? 2 : 1;

    if (selectableHeader && !hasExplicitBreak) {
      return SelectableOverflowText(
        label,
        style: baseStyle,
        textAlign: textAlign,
      );
    }

    if (!showRequiredMarker) {
      return Text(
        label,
        textAlign: textAlign,
        style: baseStyle,
        maxLines: lineCount,
        softWrap: hasExplicitBreak,
      );
    }

    if (label.endsWith(' *')) {
      final base = label.substring(0, label.length - 2);
      return RichText(
        textAlign: textAlign,
        text: TextSpan(
          style: baseStyle,
          children: [
            TextSpan(text: base),
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Color(0xFFE50000)),
            ),
          ],
        ),
        maxLines: lineCount,
        softWrap: hasExplicitBreak,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Text(
      label,
      textAlign: textAlign,
      style: baseStyle,
      maxLines: lineCount,
      softWrap: hasExplicitBreak,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final hasGroups =
        groupLabels != null && groupLabels!.length == columns.length;
    final mainHeaderHeight =
        groupedMainHeaderHeight ?? (isLaptop ? 22.0 : 26.0);
    // headerHeight is the total height, so the 1px bottom border is inside it.
    final subheaderHeight = (headerHeight != null && !hasGroups)
        ? headerHeight! - 1
        : (groupedSubheaderHeight ?? (isLaptop ? 30.0 : 38.0));
    final headerPadding = isLaptop
        ? const EdgeInsets.only(top: 4, right: 6, bottom: 4, left: 6)
        : hasGroups
        ? const EdgeInsets.symmetric(vertical: 6, horizontal: 6)
        : const EdgeInsets.only(top: 10, right: 6, bottom: 10, left: 6);
    final headerBox = Container(
      height: hasGroups ? null : (headerHeight ?? (isLaptop ? 34 : null)),
      decoration: BoxDecoration(
        color: headerBackgroundColor ?? AppColors.tableHeaderBg,
        border: hasGroups
            ? null
            : Border(
                bottom: BorderSide(
                  color: headerBottomBorderColor ?? AppColors.border,
                ),
              ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasGroups)
                  SizedBox(
                    height: mainHeaderHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _groupHeaderCells(context, fitsFlex),
                    ),
                  ),
                SizedBox(
                  height: subheaderHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < columns.length; i++)
                        _forecastColumnSlot(
                          columns[i],
                          fitsFlex,
                          _ForecastCell(
                            showLeftBorder: i != 0 || showFirstColumnLeftBorder,
                            borderColor: borderColor,
                            padding: headerEdgePadding == null
                                ? headerPadding
                                : headerPadding.copyWith(
                                    left: i == 0 ? headerEdgePadding : null,
                                    right: i == columns.length - 1
                                        ? headerEdgePadding
                                        : null,
                                  ),
                            centered: i == 0 || i == columns.length - 1, // NEW
                            child:
                                filterValues?.containsKey(i) == true &&
                                    !hasGroups
                                ? SizedBox(
                                    width: double.infinity,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _buildHeaderLabel(
                                            context,
                                            columns[i].label,
                                            textAlign:
                                                (i == 0 ||
                                                    i == columns.length - 1)
                                                ? TextAlign.center
                                                : TextAlign.left, // CHANGED
                                          ),
                                        ),
                                        ColumnFilterButton(
                                          values: filterValues![i]!,
                                          selected: activeFilters?[i],
                                          active:
                                              activeFilters?.containsKey(i) ==
                                              true,
                                          onSort: (ascending) =>
                                              onSort?.call(i, ascending),
                                          onApply: (values) =>
                                              onFilterApply?.call(i, values),
                                          onClear: () => onFilterClear?.call(i),
                                        ),
                                      ],
                                    ),
                                  )
                                : SizedBox(
                                    width: double.infinity,
                                    child: _buildHeaderLabel(
                                      context,
                                      columns[i].label,
                                      textAlign:
                                          (i == 0 || i == columns.length - 1)
                                          ? TextAlign.center
                                          : TextAlign.left, // CHANGED
                                    ),
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (hasGroups)
                  SizedBox(height: 1, child: ColoredBox(color: borderColor)),
              ],
            ),
            if (hasGroups)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SizedBox(
                  height: mainHeaderHeight + subheaderHeight,
                  child: Row(
                    children: _standaloneGroupHeaderCells(context, fitsFlex),
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (headerTopRadius == null) return headerBox;
    return ClipRRect(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(headerTopRadius!),
      ),
      child: headerBox,
    );
  }

  List<Widget> _groupHeaderCells(BuildContext context, bool fitsFlex) {
    final children = <Widget>[];
    var index = 0;
    while (index < columns.length) {
      final label = groupLabels![index];
      var end = index + 1;
      while (end < columns.length && groupLabels![end] == label) {
        end++;
      }
      final flex = columns
          .sublist(index, end)
          .fold<int>(0, (sum, column) => sum + column.flex);
      final minWidth = columns
          .sublist(index, end)
          .fold<double>(0, (sum, column) => sum + column.minWidth);
      final child = Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: borderColor),
            bottom: end - index > 1
                ? BorderSide(color: borderColor)
                : BorderSide.none,
            right: end == columns.length
                ? BorderSide(color: borderColor)
                : BorderSide.none,
          ),
        ),
        child: label == null || end - index == 1
            ? const SizedBox.shrink()
            : Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: (headerTextStyle ?? AppTextStyles.tableHeader)
                          .copyWith(
                            fontSize: headerTextStyle?.fontSize,
                            fontWeight: FontWeight.w500,
                            height: 1.1,
                          ),
                    ),
                  ),
                  if (filterValues?.containsKey(index) == true)
                    ColumnFilterButton(
                      values: filterValues![index]!,
                      selected: activeFilters?[index],
                      active: activeFilters?.containsKey(index) == true,
                      onSort: (ascending) => onSort?.call(index, ascending),
                      onApply: (values) => onFilterApply?.call(index, values),
                      onClear: () => onFilterClear?.call(index),
                    ),
                ],
              ),
      );
      children.add(
        fitsFlex
            ? Expanded(flex: flex, child: child)
            : SizedBox(width: minWidth, child: child),
      );
      index = end;
    }
    return children;
  }

  List<Widget> _standaloneGroupHeaderCells(
    BuildContext context,
    bool fitsFlex,
  ) {
    final children = <Widget>[];

    for (var index = 0; index < columns.length; index++) {
      final label = groupLabels![index];
      final isStandalone =
          (index == 0 || groupLabels![index - 1] != label) &&
          (index == columns.length - 1 || groupLabels![index + 1] != label);

      children.add(
        _forecastColumnSlot(
          columns[index],
          fitsFlex,
          isStandalone && label != null
              ? Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: (headerTextStyle ?? AppTextStyles.tableHeader)
                            .copyWith(
                              fontSize: headerTextStyle?.fontSize,
                              fontWeight: FontWeight.w500,
                              height: 1.1,
                            ),
                      ),
                    ),
                    if (filterValues?.containsKey(index) == true)
                      ColumnFilterButton(
                        values: filterValues![index]!,
                        selected: activeFilters?[index],
                        active: activeFilters?.containsKey(index) == true,
                        onSort: (ascending) => onSort?.call(index, ascending),
                        onApply: (values) => onFilterApply?.call(index, values),
                        onClear: () => onFilterClear?.call(index),
                      ),
                  ],
                )
              : const IgnorePointer(child: SizedBox.expand()),
        ),
      );
    }

    return children;
  }
}

// ═══════════════════════════════════════════════════════════════════
// _ForecastDataRow (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _ForecastDataRow extends StatelessWidget {
  final List<ForecastTableColumn> columns;
  final List<Widget> cells;
  final bool fitsFlex;
  final bool showOuterBorder;
  final Color? backgroundColor;
  final VoidCallback? onTap;
  final bool showFirstColumnLeftBorder;
  final bool showBottomBorder;
  final Color dividerColor;
  final double dividerWidth;
  final double? cellHeight;
  final EdgeInsetsGeometry cellPadding;
  final Color cellBorderColor;
  final double horizontalPadding;

  const _ForecastDataRow({
    super.key,
    required this.columns,
    required this.cells,
    required this.fitsFlex,
    required this.showOuterBorder,
    this.backgroundColor,
    this.onTap,
    required this.showFirstColumnLeftBorder,
    required this.showBottomBorder,
    required this.dividerColor,
    required this.dividerWidth,
    required this.cellHeight,
    required this.cellPadding,
    required this.cellBorderColor,
    this.horizontalPadding = 0,
  });

  @override
  Widget build(BuildContext context) {
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _forecastColumnSlot(
              columns[i],
              fitsFlex,
              _ForecastCell(
                showLeftBorder: i != 0 || showFirstColumnLeftBorder,
                height: cellHeight,
                padding: cellPadding,
                borderColor: cellBorderColor,
                centered: i == 0 || i == columns.length - 1, // NEW
                child: cells[i],
              ),
            ),
        ],
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        border: Border(
          bottom: showBottomBorder
              ? BorderSide(color: dividerColor, width: dividerWidth)
              : BorderSide.none,
        ),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
        child: onTap == null ? row : InkWell(onTap: onTap, child: row),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// _ForecastCell — laptop aware
// ═══════════════════════════════════════════════════════════════════
class _ForecastCell extends StatelessWidget {
  final Widget child;
  final bool showLeftBorder;
  final double? height;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final bool centered; // NEW

  const _ForecastCell({
    required this.child,
    this.showLeftBorder = true,
    this.height,
    this.padding = const EdgeInsets.only(
      top: 10,
      right: 4,
      bottom: 10,
      left: 4,
    ),
    this.borderColor = AppColors.border,
    this.centered = true, // NEW: default stays centered
  });

  @override
  Widget build(BuildContext context) {
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final effectivePadding = isLaptop
        ? const EdgeInsets.only(top: 2, bottom: 2, left: 4, right: 4)
        : padding;

    return Container(
      height: height,
      constraints: height == null ? const BoxConstraints(minHeight: 50) : null,
      padding: effectivePadding,
      decoration: BoxDecoration(
        border: Border(
          left: showLeftBorder
              ? BorderSide(color: borderColor)
              : BorderSide.none,
        ),
      ),
      alignment: centered ? Alignment.center : Alignment.centerLeft, // CHANGED
      child: DefaultTextStyle(
        textAlign: centered ? TextAlign.center : TextAlign.left, // NEW
        style: AppTextStyles.tableData.copyWith(
          fontSize: isLaptop ? 10 : 14,
          fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
          height: 1.2,
          color: const Color(0xFF3E3E3E),
        ),
        child: child,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ForecastStatusPill — laptop aware
// ═══════════════════════════════════════════════════════════════════
class ForecastStatusPill extends StatelessWidget {
  final String label;
  final Color bgColor;
  final Color textColor;

  const ForecastStatusPill({
    super.key,
    required this.label,
    required this.bgColor,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    // 🆕 laptop (1024-1440) → 95×24 pill, 6px padding, 10/w500, arrow 18.
    //    Others → 120×28, 8px padding, 12/w600, arrow 24.
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    final pillWidth = isLaptop ? 95.0 : 120.0;
    final pillHeight = isLaptop ? 24.0 : 28.0;
    final pillPadH = isLaptop ? 6.0 : 8.0;
    final labelFontSize = isLaptop ? 10.0 : 12.0;
    final labelWeight = isLaptop ? FontWeight.w500 : FontWeight.w600;
    final arrowSize = isLaptop ? 18.0 : 24.0;

    return Container(
      width: pillWidth,
      height: pillHeight,
      padding: EdgeInsets.symmetric(horizontal: pillPadH),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                maxLines: 1,
                style: AppTextStyles.statusPillText.copyWith(
                  color: textColor,
                  fontSize: labelFontSize,
                  fontWeight: labelWeight,
                ),
              ),
            ),
          ),
          Icon(Icons.arrow_drop_down, size: arrowSize, color: textColor),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ORDER BOOK TABLE (unchanged from original)
// ═══════════════════════════════════════════════════════════════════
class _ColumnSpec {
  final String label;
  final double width;
  final bool hasFilter;
  final String Function(OrderRow row)? valueOf;

  const _ColumnSpec(
    this.label,
    this.width, {
    this.hasFilter = true,
    this.valueOf,
  });
}

String _valueCsNumber(OrderRow r) => r.csNumber;
String _valueBuyer(OrderRow r) => r.buyer;
String _valueBrand(OrderRow r) => r.brand;
String _valueStyle(OrderRow r) => r.style;
String _valuePo(OrderRow r) => r.po;
String _valueFactory(OrderRow r) => r.factory;
String _valueOrderQty(OrderRow r) => r.orderQty;
String _valueShipDate(OrderRow r) => r.shipDate;
String _valueHealth(OrderRow r) => r.healthStatus?.label ?? '—';
String _valueStage(OrderRow r) =>
    r.currentStage?.label.replaceAll('\n', ' ') ?? '—';
String _valuePcdDate(OrderRow r) => r.pcdDate;
String _valueAlert(OrderRow r) => r.alert;
String _valueTna(OrderRow r) => r.tna;
String _valuePriority(OrderRow r) => r.priority?.label ?? '—';

const double _orderBookHeaderHeight = 48;
const double _orderBookRowHeight = 56;
const double _obHeaderHeight = 44;
const double _obRowHeight = 44;
const Color _orderBookTableTextColor = Color(0xFF242424);
const Color _orderBookLinkColor = Color(0xFF2084FF);

TextStyle _orderBookDataTextStyle(BuildContext context) =>
    Responsive.tableRowText(
      context,
      AppTextStyles.tableData.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        height: 1.2,
        letterSpacing: 0,
      ),
    );

List<_ColumnSpec> _columnsFor(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;

  if (w >= 1024 && w < 1920) {
    return const [
      _ColumnSpec('SL', 40, hasFilter: false),
      _ColumnSpec('OAN', 75, valueOf: _valueCsNumber),
      _ColumnSpec('Buyer', 90, valueOf: _valueBuyer),
      _ColumnSpec('Brand', 85, valueOf: _valueBrand),
      _ColumnSpec('Style', 110, valueOf: _valueStyle),
      _ColumnSpec('PO', 65, valueOf: _valuePo),
      _ColumnSpec('Order Qty', 90, valueOf: _valueOrderQty),
      _ColumnSpec('Ship date', 85, valueOf: _valueShipDate),
      _ColumnSpec('PCD date', 85, valueOf: _valuePcdDate),
      _ColumnSpec('Factory', 80, valueOf: _valueFactory),
      _ColumnSpec('Health\n(Risk Score)', 75, valueOf: _valueHealth),
      _ColumnSpec('Current\nStage', 85, valueOf: _valueStage),
      _ColumnSpec('Alert', 90, valueOf: _valueAlert),
      _ColumnSpec('TNA', 75, valueOf: _valueTna),
      _ColumnSpec('Priority', 95, valueOf: _valuePriority),
      _ColumnSpec('Action', 65, hasFilter: false),
    ];
  }

  return const [
    _ColumnSpec('SL', 48, hasFilter: false),
    _ColumnSpec('OAN', 100, valueOf: _valueCsNumber),
    _ColumnSpec('Buyer', 133, valueOf: _valueBuyer),
    _ColumnSpec('Brand', 80, valueOf: _valueBrand),
    _ColumnSpec('Style', 134, valueOf: _valueStyle),
    _ColumnSpec('PO', 80, valueOf: _valuePo),
    _ColumnSpec('Order Qty', 104, valueOf: _valueOrderQty),
    _ColumnSpec('Ship date', 106, valueOf: _valueShipDate),
    _ColumnSpec('PCD date', 110, valueOf: _valuePcdDate),
    _ColumnSpec('Factory', 90, valueOf: _valueFactory),
    _ColumnSpec('Health\n(Risk Score)', 104, valueOf: _valueHealth),
    _ColumnSpec('Current\nStage', 104, valueOf: _valueStage),
    _ColumnSpec('Alert', 133, valueOf: _valueAlert),
    _ColumnSpec('TNA', 100, valueOf: _valueTna),
    _ColumnSpec('Priority', 90, valueOf: _valuePriority),
    _ColumnSpec('Action', 72, hasFilter: false),
  ];
}

List<String> _distinctValues(_ColumnSpec column, List<OrderRow> rows) {
  final valueOf = column.valueOf;
  if (valueOf == null) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final row in rows) {
    if (seen.add(valueOf(row))) result.add(valueOf(row));
  }
  return result;
}

/// Column definition for list pages that use the shared table treatment but
/// do not use an [OrderRow].  Keeping this in the universal table file means
/// every list page shares the same header, borders and responsive cell rules.
class UniversalListColumn<T> {
  final String label;
  final int flex;
  final String Function(T row) valueOf;
  final TextAlign textAlign;
  final bool hasFilter;
  final Widget Function(BuildContext context, T row)? cellBuilder;

  /// Overrides the shared header text style for this column.
  final TextStyle? headerStyle;

  /// Header label alignment when it should differ from [textAlign]
  /// (e.g. left-aligned headers over centered cells).
  final TextAlign? headerAlign;

  /// Replaces the header label with a widget (e.g. a select-all checkbox).
  final Widget Function(BuildContext context)? headerBuilder;

  /// When true the whole cell (not only the text line) shows the text
  /// (I-beam) cursor — for plain, non-clickable text cells. Off by default.
  final bool textCursor;

  /// A cursor for the whole cell (e.g. the hand for a link cell). Wins over
  /// [textCursor]. Null by default: the cell keeps whatever its content shows.
  final MouseCursor? cellCursor;

  /// Set on the SL column ([UniversalListColumn.serial]): the row's number
  /// as shown, which the table works out — across pages, and of the
  /// filtered result while a column filter or sort is on.
  final String Function(int serial)? serialText;

  /// Builds an SL cell from its text, to keep a page's own text style.
  final Widget Function(BuildContext context, String text)? serialCell;

  /// The column's key on the server (a listquery column, normally the row's
  /// JSON field), for a table in server mode ([UniversalTableWidget.server]):
  /// the column then gets the server-side Excel filter. Null: no filter in
  /// server mode. Also names the column in the Excel export.
  final String? filterKey;

  const UniversalListColumn({
    required this.label,
    required this.valueOf,
    this.flex = 1,
    this.textAlign = TextAlign.left,
    this.hasFilter = false,
    this.cellBuilder,
    this.headerStyle,
    this.headerAlign,
    this.headerBuilder,
    this.textCursor = false,
    this.cellCursor,
    this.filterKey,
  }) : serialText = null,
       serialCell = null;

  /// The SL column: the table numbers the rows (01, 02, … by default, see
  /// [format]), continuing across pages and restarting at 1 for a filtered
  /// result. It has no filter.
  UniversalListColumn.serial({
    this.label = 'SL',
    this.flex = 1,
    this.textAlign = TextAlign.center,
    this.headerStyle,
    this.headerAlign,
    String Function(int serial)? format,
    Widget Function(BuildContext context, String text)? cell,
  }) : valueOf = _noValue,
       hasFilter = false,
       cellBuilder = null,
       headerBuilder = null,
       textCursor = true,
       cellCursor = null,
       filterKey = null,
       serialText = format ?? _twoDigits,
       serialCell = cell;

  static String _noValue(Object? _) => '';
  static String _twoDigits(int n) => n.toString().padLeft(2, '0');
}

/// A list page's own (backend) paging, handed to [UniversalTableWidget] so
/// it can draw the pager — and page a filtered result itself while a column
/// filter or sort is on.
class TablePager {
  /// The page shown, from 1.
  final int page;
  final int pageCount;
  final ValueChanged<int> onPageChanged;

  /// Rows on a full page.
  final int pageSize;

  const TablePager({
    required this.page,
    required this.pageCount,
    required this.onPageChanged,
    required this.pageSize,
  });
}

class UniversalTableWidget<T> extends StatefulWidget {
  /// Unique identifier for this table's saved filter/sort state (e.g.
  /// 'order_book', 'buyer_list'). Required so [TableFilterStore] can keep
  /// each page's filters separate and restore them when the table is
  /// rebuilt (e.g. after navigating away and back).
  final String pageKey;

  /// The complete, unpaginated data set when [rows] contains only the
  /// current page.
  ///
  /// Filter choices are collected from this list. While a column filter or
  /// sort is active, the table also applies it to this list so matches from
  /// every page are shown, rather than only matches from [rows]. When null,
  /// [rows] remains the data source for backwards compatibility.
  final List<T>? allRows;
  final List<T> rows;
  final List<UniversalListColumn<T>>? columns;
  final void Function(OrderRow row, RowAction action)? onRowAction;

  /// Tapping a row's OAN link. When null it falls back to
  /// [onRowAction] with [RowAction.viewPo].
  final void Function(OrderRow row)? onOanTap;
  final void Function(OrderRow row)? onPoTap;
  final bool pinHeader;

  /// Appends a summary row under the table that totals the page's Order
  /// Qty and counts the POs and styles of [totalRows].
  final bool showTotalRow;

  /// Every row of the list when the table is showing one page of a longer
  /// one, so the summary row's PO and style counts cover the whole list
  /// instead of changing as the user pages through it. The Order Qty total
  /// stays per-page either way. The table's own column filters still apply.
  /// Defaults to [rows].
  final List<OrderRow>? totalRows;

  /// Number of rows on earlier pages, so SL continues across pages.
  final int serialStart;

  /// Tapping anywhere on a row of a table built from [columns]. Cells with
  /// their own tap handler (links, buttons) take precedence.
  final void Function(T row)? onRowTap;

  /// Row/header heights for a table built from [columns]; defaults match the
  /// Order Book table.
  final double rowHeight;
  final double headerHeight;

  /// When true a row is at least [rowHeight] tall and grows to fit the
  /// tallest cell, so wrapped text is never cut off.
  final bool autoRowHeight;
  final bool autoAlign;

  /// The page's own paging, for a table built from [columns]. The table
  /// then draws the pager itself: the page's pages as they are, or — while
  /// a column filter or sort is on, over [allRows] — the filtered result in
  /// pages of [TablePager.pageSize], from page 1, with "Showing 1–10 of 29
  /// (filtered from 85)". The page must not draw its own pager as well.
  final TablePager? pager;

  /// Server mode: rows, paging, column filters (on columns with a
  /// [UniversalListColumn.filterKey]), sort, the filter popups' value lists
  /// and the export all come from backend2's listquery over the FULL data
  /// set — [rows], [allRows] and [pager] are then ignored. The table draws
  /// "Showing 1–10 of 23 (filtered from 85)", the pager, the active-filter
  /// chips and "No rows match the filters" itself.
  final ServerListSource<T>? server;

  /// Server mode: the page's search box, ANDed with the column filters.
  final String serverSearch;

  /// Server mode: the page's own filter bar and fixed scope (factory,
  /// dates, status, tab…), sent with every request.
  final Map<String, String> serverParams;

  /// Server mode: rows per page.
  final int serverPageSize;

  /// Server mode: the chip bar's / empty result's "Clear all" — the page
  /// also clears its search box and filter bar here, so it clears
  /// everything ("Clear filters" buttons should call
  /// TableFilterStore.clearTable(pageKey) and clear their own controls).
  final VoidCallback? onClearAllFilters;

  /// Server mode: shows "Export to Excel", saving the filtered rows as
  /// [exportName].xlsx (the visible columns with a filterKey, in order).
  final String? exportName;

  /// Server mode: bump to refetch the current page (e.g. after a row was
  /// deleted or changed).
  final int serverReloadToken;

  /// Local mode: the page's own search box / filter bar has narrowed
  /// [rows]/[allRows]. An empty result then says "No rows match the
  /// filters" (with Clear all → [onClearAllFilters]) instead of
  /// [emptyText], and the pager says "(filtered from [unfilteredCount])".
  final bool pageFiltered;

  /// Local mode: how many rows the list has before the page's own search
  /// box / filter bar, for "Showing 1–10 of 23 (filtered from 85)".
  final int? unfilteredCount;

  /// Under the header when the list itself is empty (nothing filtered).
  /// The header always stays.
  final String emptyText;

  const UniversalTableWidget({
    super.key,
    required this.pageKey,
    required this.rows,
    this.allRows,
    this.columns,
    this.onRowTap,
    this.rowHeight = _orderBookRowHeight,
    this.headerHeight = _orderBookHeaderHeight,
    this.autoRowHeight = false,
    this.onRowAction,
    this.onOanTap,
    this.pinHeader = false,
    this.showTotalRow = false,
    this.totalRows,
    this.serialStart = 0,
    this.autoAlign = true,
    this.pager,
    this.onPoTap,
    this.server,
    this.serverSearch = '',
    this.serverParams = const {},
    this.serverPageSize = 10,
    this.onClearAllFilters,
    this.exportName,
    this.serverReloadToken = 0,
    this.pageFiltered = false,
    this.unfilteredCount,
    this.emptyText = 'No records found',
  });

  @override
  State<UniversalTableWidget<T>> createState() =>
      _UniversalTableWidgetState<T>();
}

class _UniversalTableWidgetState<T> extends State<UniversalTableWidget<T>> {
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumnIndex;
  bool _sortAscending = true;

  /// The page of a filtered or sorted result the table is paging itself
  /// (see [UniversalTableWidget.pager]), from 1. Back to 1 on every filter
  /// or sort change.
  int _ownPage = 1;

  /// Column operations need the complete collection, not just the slice the
  /// parent selected for its pagination control.
  List<T> get _filterSourceRows => widget.allRows ?? widget.rows;

  /// A column filter or sort is on.
  bool get _columnOperation =>
      _activeFilters.isNotEmpty || _sortColumnIndex != null;

  /// Preserve the parent's paginated view until the user performs a column
  /// operation. Once they do, use the complete collection so results on
  /// later pages are not silently excluded.
  List<T> get _displaySourceRows =>
      _columnOperation ? _filterSourceRows : widget.rows;

  /// Server mode's state (see [UniversalTableWidget.server]).
  ServerListController<T>? _server;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(widget.pageKey));
    final sort = TableFilterStore.getSort(widget.pageKey);
    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
    TableFilterStore.addResetListener(widget.pageKey, _onStoreReset);
    _startServer();
  }

  void _startServer() {
    final source = widget.server;
    if (source == null) return;
    _server = ServerListController<T>(
      pageKey: widget.pageKey,
      source: source,
      pageSize: widget.serverPageSize,
      search: widget.serverSearch,
      params: widget.serverParams,
    )..addListener(_onServerChanged);
    _server!.refresh();
  }

  void _onServerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant UniversalTableWidget<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageKey != widget.pageKey) {
      TableFilterStore.removeResetListener(oldWidget.pageKey, _onStoreReset);
      TableFilterStore.addResetListener(widget.pageKey, _onStoreReset);
    }
    final server = _server;
    if (widget.server == null) {
      server?.dispose();
      _server = null;
    } else if (server == null || oldWidget.pageKey != widget.pageKey) {
      server?.dispose();
      _startServer();
    } else {
      server.source = widget.server!;
      server.setSearch(widget.serverSearch);
      server.setParams(widget.serverParams);
      if (oldWidget.serverReloadToken != widget.serverReloadToken) {
        server.refresh();
      }
    }
  }

  @override
  void dispose() {
    TableFilterStore.removeResetListener(widget.pageKey, _onStoreReset);
    _server?.dispose();
    super.dispose();
  }

  /// The page's "Clear filters" (TableFilterStore.clearTable) or a menu
  /// change reset this table: no column filter, no sort.
  void _onStoreReset() {
    if (!mounted) return;
    _server?.clearColumnFilters();
    setState(() {
      _activeFilters = {};
      _sortColumnIndex = null;
      _sortAscending = true;
      _ownPage = 1;
    });
  }

  /// The chip bar's / empty result's "Clear all": every column filter and
  /// the sort, and the page's search box and filter bar too
  /// ([UniversalTableWidget.onClearAllFilters]) — everything on the page.
  void _clearAll() {
    TableFilterStore.clearTable(widget.pageKey);
    widget.onClearAllFilters?.call();
  }

  /// Something narrows a local-mode list: a column filter, or the page's
  /// own search box / filter bar.
  bool get _localFiltered => _activeFilters.isNotEmpty || widget.pageFiltered;

  /// Under a local-mode header when there are no rows to show: why, and
  /// (when filtered) how to get rows back. The header always stays.
  Widget? _localEmptyRow(bool empty) {
    if (!empty) return null;
    if (_localFiltered) {
      return TableEmptyFilterMessage(
        onClearAll: _activeFilters.isNotEmpty || widget.onClearAllFilters != null
            ? _clearAll
            : null,
      );
    }
    return _ServerMessageRow(text: widget.emptyText);
  }

  /// A chip's ✕: that column's filter only (its sort, if any, stays).
  void _removeFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  /// [rows] minus everything the active column filters exclude.
  List<OrderRow> _applyFilters(List<OrderRow> rows) {
    final columns = _columnsFor(context);
    return rows.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = columns[entry.key].valueOf!;
        if (!entry.value.contains(valueOf(row))) return false;
      }
      return true;
    }).toList();
  }

  List<OrderRow> get _visibleRows {
    final columns = _columnsFor(context);
    final source = widget.allRows != null
        ? _displaySourceRows.cast<OrderRow>()
        : (_activeFilters.isNotEmpty || _sortColumnIndex != null) &&
              widget.totalRows != null
        ? widget.totalRows!
        : widget.rows.cast<OrderRow>();
    var result = _applyFilters(source);

    final sortIndex = _sortColumnIndex;
    if (sortIndex != null) {
      final valueOf = columns[sortIndex].valueOf!;
      result.sort((a, b) {
        final cmp = compareTableValues(valueOf(a), valueOf(b));
        return _sortAscending ? cmp : -cmp;
      });
    }
    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _ownPage = 1;
    });
    TableFilterStore.setSort(widget.pageKey, columnIndex, ascending);
  }

  /// An OrderRow (Order Book) column's filter values: only what the other
  /// column filters leave (cascading, as the generic mode).
  List<String> _orderRowValuesFor(int column) {
    final columns = _columnsFor(context);
    return cascadingValues<OrderRow>(
      rows:
          widget.allRows?.cast<OrderRow>() ??
          widget.totalRows ??
          widget.rows.cast<OrderRow>(),
      activeFilters: _activeFilters,
      valueOf: (row, c) => columns[c].valueOf?.call(row) ?? '',
      column: column,
    );
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final generic = widget.columns;
    final allValues = generic != null
        ? _genericDistinctValues(generic[columnIndex], generic, columnIndex)
        : _orderRowValuesFor(columnIndex);
    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      if (_sortColumnIndex == columnIndex) _sortColumnIndex = null;
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(widget.pageKey, null, _sortAscending);
    }
  }

  @override
  Widget build(BuildContext context) {
    final genericColumns = widget.columns;
    if (genericColumns != null) {
      return _buildGenericTable(context, genericColumns);
    }
    // With a pager, a filtered or sorted result is paged by the table (see
    // [UniversalTableWidget.pager]), numbered from 1.
    final slice = tablePageSlice(
      matched: _visibleRows,
      columnOperation: _columnOperation,
      filtered: _activeFilters.isNotEmpty,
      unfilteredCount:
          (widget.allRows?.length ??
          widget.totalRows?.length ??
          widget.rows.length),
      usesAllRows: widget.allRows != null || widget.totalRows != null,
      pager: widget.pager,
      ownPage: _ownPage,
      onOwnPageChanged: (page) => setState(() => _ownPage = page),
      serialStart: widget.serialStart,
      pageFiltered: widget.pageFiltered,
      pageUnfilteredCount: widget.unfilteredCount,
      summaryStyle: _orderBookDataTextStyle(
        context,
      ).copyWith(color: AppColors.textSecondary),
    );
    final rows = slice.rows;
    final columns = _columnsFor(context);

    // The Order Book table never scrolls horizontally: every column flexes
    // by its spec width so the whole set always fits the viewport. Cells
    // that run out of room truncate and reveal the full value on hover.
    const fitsFlex = true;

    final header = _HeaderRow(
      columns: columns,
      fitsFlex: fitsFlex,
      allRows:
          widget.allRows?.cast<OrderRow>() ??
          widget.totalRows ??
          widget.rows.cast<OrderRow>(),
      valuesFor: _orderRowValuesFor,
      activeFilters: _activeFilters,
      sortColumnIndex: _sortColumnIndex,
      onSort: _applySort,
      onFilterApply: _applyFilter,
      onClear: _clearColumn,
    );
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Nothing to show: the header stays, with why.
        ?_localEmptyRow(rows.isEmpty),
        for (var i = 0; i < rows.length; i++)
          _DataRow(
            row: rows[i],
            serial: slice.firstSerial + i,
            fitsFlex: fitsFlex,
            onAction: widget.onRowAction,
            onOanTap: widget.onOanTap,
            onPoTap: widget.onPoTap,
            onRowTap: widget.onRowTap == null
                ? null
                : (r) => widget.onRowTap!(r as T),
          ),
      ],
    );

    final totalRow = widget.showTotalRow
        ? _TotalRow(
            rows: rows,
            // The PO and style counts cover the whole list when the caller
            // hands one over, so they stay put while paging. Column filters
            // apply to them exactly as they do to the body.
            countRows: widget.totalRows == null
                ? rows
                : _applyFilters(widget.totalRows!),
            fitsFlex: fitsFlex,
          )
        : null;

    // The active column filters, as chips above the header.
    final chips = TableFilterChips.orNull(
      columnLabels: [for (final c in columns) c.label],
      activeFilters: _activeFilters,
      onRemove: _removeFilter,
      onClearAll: _clearAll,
    );

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      child: widget.pinHeader
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?chips,
                header,
                Expanded(child: SingleChildScrollView(child: body)),
                ?totalRow,
                ?slice.footer,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [?chips, header, body, ?totalRow, ?slice.footer],
            ),
    );
  }

  /// The values to list in column [columnIndex]'s filter popup. Only rows
  /// that pass every OTHER column's active filter count, so filtering by
  /// Category narrows the Item Name list to the items in that category.
  /// This column's own filter is left out, so its selection can be changed.
  List<String> _genericDistinctValues(
    UniversalListColumn<T> column,
    List<UniversalListColumn<T>> columns,
    int columnIndex,
  ) {
    final seen = <String>{};
    final result = <String>[];
    for (final row in _filterSourceRows) {
      // Does this row pass the other columns' filters?
      var passes = true;
      for (final entry in _activeFilters.entries) {
        if (entry.key == columnIndex) continue; // skip this column's own filter
        if (entry.key >= columns.length) continue;
        if (!entry.value.contains(columns[entry.key].valueOf(row))) {
          passes = false;
          break;
        }
      }
      if (!passes) continue;

      final value = column.valueOf(row);
      if (seen.add(value)) result.add(value);
    }
    return result;
  }

  List<T> _genericVisibleRows(List<UniversalListColumn<T>> columns) {
    final result = _displaySourceRows.where((row) {
      for (final entry in _activeFilters.entries) {
        if (entry.key >= columns.length) continue;
        if (!entry.value.contains(columns[entry.key].valueOf(row))) {
          return false;
        }
      }
      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;
    if (sortIndex != null && sortIndex < columns.length) {
      final valueOf = columns[sortIndex].valueOf;
      result.sort((a, b) {
        final cmp = compareTableValues(valueOf(a), valueOf(b));
        return _sortAscending ? cmp : -cmp;
      });
    }
    return result;
  }

  Widget _buildGenericTable(
    BuildContext context,
    List<UniversalListColumn<T>> columns,
  ) {
    final server = _server;
    final matched = server != null
        ? (server.page?.items ?? <T>[])
        : _genericVisibleRows(columns);
    final headerStyle = Responsive.tableHeaderText(
      context,
      AppTextStyles.tableHeader.copyWith(
        color: _orderBookTableTextColor,
        fontWeight: FontWeight.w600,
      ),
    );
    final dataStyle = _orderBookDataTextStyle(
      context,
    ).copyWith(color: _orderBookTableTextColor);
    final slice = server != null
        ? _serverSlice(server, matched, dataStyle)
        : tablePageSlice(
            matched: matched,
            columnOperation: _columnOperation,
            filtered: _activeFilters.isNotEmpty,
            unfilteredCount: _filterSourceRows.length,
            usesAllRows: widget.allRows != null,
            pager: widget.pager,
            ownPage: _ownPage,
            onOwnPageChanged: (page) => setState(() => _ownPage = page),
            serialStart: widget.serialStart,
            pageFiltered: widget.pageFiltered,
            pageUnfilteredCount: widget.unfilteredCount,
            summaryStyle: dataStyle.copyWith(color: AppColors.textSecondary),
          );
    final rows = slice.rows;
    final firstSerial = slice.firstSerial;

    Widget slot(int index, Widget child) => Expanded(
      flex: columns[index].flex,
      child: Container(
        constraints: BoxConstraints(
          minHeight: widget.rowHeight < 44 || widget.headerHeight < 44 ? 0 : 44,
        ),
        decoration: index > 0
            ? const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.border)),
              )
            : null,
        child: child,
      ),
    );

    AlignmentGeometry alignmentFor(TextAlign align) => switch (align) {
      TextAlign.center => Alignment.center,
      TextAlign.right => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };

    bool isActionColumn(int i) {
      final label = columns[i].label.trim().toLowerCase();
      return label == 'action' || label == 'actions';
    }

    // Which alignment column [i] really uses.
    TextAlign alignOf(int i) {
      if (!widget.autoAlign) return columns[i].textAlign;
      if (i == 0) return TextAlign.center; // SL / #
      if (i == columns.length - 1 && isActionColumn(i)) {
        return TextAlign.center; // Action
      }
      return TextAlign.left;
    }

    TextAlign headerAlignOf(int i) => widget.autoAlign
        ? alignOf(i)
        : (columns[i].headerAlign ?? columns[i].textAlign);

    final header = Container(
      height: widget.headerHeight,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            slot(
              i,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Expanded(
                      child:
                          columns[i].headerBuilder?.call(context) ??
                          Text(
                            columns[i].label,
                            style: columns[i].headerStyle ?? headerStyle,
                            textAlign: headerAlignOf(i),

                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                    ),
                    if (server != null && columns[i].filterKey != null)
                      _serverFilterButton(server, columns[i].filterKey!)
                    else if (server == null && columns[i].hasFilter)
                      ColumnFilterButton(
                        values: _genericDistinctValues(columns[i], columns, i),
                        selected: _activeFilters[i],
                        iconColor: _orderBookTableTextColor,
                        active:
                            _activeFilters.containsKey(i) ||
                            _sortColumnIndex == i,
                        onSort: (ascending) => _applySort(i, ascending),
                        onApply: (values) => _applyFilter(i, values),
                        onClear: () => _clearColumn(i),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    // An SL cell: the number the table works out for rows[r].
    Widget serialCellFor(int i, int r) {
      final text = columns[i].serialText!(firstSerial + r);
      return columns[i].serialCell?.call(context, text) ??
          _EllipsisCell(text, style: dataStyle, textAlign: alignOf(i));
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The column filters left nothing: the header stays, with why.
        if (server != null)
          ?_serverEmptyRow(server, rows.isEmpty)
        else
          ?_localEmptyRow(rows.isEmpty),
        for (final (r, row) in rows.indexed)
          InkWell(
            onTap: widget.onRowTap == null ? null : () => widget.onRowTap!(row),
            child: Container(
              height: widget.autoRowHeight ? null : widget.rowHeight,
              constraints: widget.autoRowHeight
                  ? BoxConstraints(minHeight: widget.rowHeight)
                  : null,
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.border)),
              ),
              child: _fitRow(
                widget.autoRowHeight,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < columns.length; i++)
                      slot(
                        i,
                        _cellCursor(
                          columns[i].textCursor,
                          cursor: columns[i].cellCursor,
                          Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: widget.rowHeight < 44 ? 4 : 10,
                            ),
                            child: Align(
                              alignment: alignmentFor(alignOf(i)), // CHANGED
                              child: columns[i].serialText != null
                                  ? serialCellFor(i, r)
                                  : columns[i].cellBuilder?.call(
                                          context,
                                          row,
                                        ) ??
                                        _EllipsisCell(
                                          columns[i].valueOf(row),
                                          style: dataStyle,
                                          textAlign: alignOf(i), // CHANGED
                                        ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );

    final footer = slice.footer;

    // The active column filters, as chips above the header (server mode:
    // with the Export button and a loading bar).
    final chips = server != null
        ? _serverToolbar(server, columns)
        : TableFilterChips.orNull(
            columnLabels: [for (final c in columns) c.label],
            activeFilters: _activeFilters,
            onRemove: _removeFilter,
            onClearAll: _clearAll,
          );

    return Container(
      width: double.infinity,
      color: AppColors.surface,
      child: widget.pinHeader
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?chips,
                header,
                Expanded(child: SingleChildScrollView(child: body)),
                ?footer,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [?chips, header, body, ?footer],
            ),
    );
  }

  // ---- Server mode ---------------------------------------------------------

  /// The page the server sent, numbered from its first row, with the pager
  /// and "Showing 1–10 of 23 (filtered from 85)" always on.
  TablePageSlice<T> _serverSlice(
    ServerListController<T> server,
    List<T> rows,
    TextStyle dataStyle,
  ) {
    final page = server.page;
    return TablePageSlice(
      rows: rows,
      firstSerial: (page?.serialStart ?? 0) + 1,
      footer: page == null
          ? null
          : _TablePagerBar(
              summary: page.showingLabel,
              summaryStyle: dataStyle.copyWith(color: AppColors.textSecondary),
              page: page.page,
              pageCount: page.pageCount,
              onPageChanged: server.setPage,
            ),
    );
  }

  Widget _serverFilterButton(ServerListController<T> server, String key) =>
      ServerColumnFilterButton(
        key: ValueKey('server-filter-$key'),
        column: key,
        filter: server.filters[key],
        sorted: server.query.sort == key,
        iconColor: _orderBookTableTextColor,
        loadValues: (valueSearch) =>
            server.fetchValues(key, valueSearch: valueSearch),
        onSort: (ascending) => server.setSort(key, ascending: ascending),
        onApply: (filter) => server.setFilter(key, filter),
        onClear: () => server.clearColumn(key),
      );

  /// Under the header when there is nothing to show: why, and how to get
  /// rows back. Null while rows are shown or the first page is loading.
  Widget? _serverEmptyRow(ServerListController<T> server, bool empty) {
    if (server.error != null) {
      return _ServerMessageRow(
        text: 'Could not load the list.',
        action: 'Retry',
        onAction: server.refresh,
      );
    }
    if (!empty || server.page == null) return null;
    if (server.isFiltered) {
      return TableEmptyFilterMessage(onClearAll: _clearAll);
    }
    return _ServerMessageRow(text: widget.emptyText);
  }

  /// Above the header: the active column filters as chips ("Buyer: Redtape
  /// ✕") with "Clear all", "Export to Excel", and a loading bar.
  Widget? _serverToolbar(
    ServerListController<T> server,
    List<UniversalListColumn<T>> columns,
  ) {
    final labels = {
      for (final c in columns)
        if (c.filterKey != null) c.filterKey!: c.label,
    };
    final chips = [
      for (final f in server.filters.values)
        (
          label: describeListFilter(labels[f.column] ?? f.column, f),
          onRemove: () => server.setFilter(f.column, null),
        ),
    ];
    final canExport =
        widget.exportName != null && server.source.downloadExcel != null;
    // Shown whenever anything narrows the list — a column filter, the
    // search box or the page's filter bar — not only with chips.
    final canClear = server.isFiltered;
    final style = AppTextStyles.tableData.copyWith(
      fontSize: 12,
      color: AppColors.textPrimary,
    );
    final link = style.copyWith(
      color: AppColors.primary,
      fontWeight: FontWeight.w600,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (chips.isNotEmpty || canExport || canClear)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final chip in chips)
                        InputChip(
                          label: Text(chip.label, style: style),
                          onDeleted: chip.onRemove,
                          deleteButtonTooltipMessage: 'Remove filter',
                          deleteIconColor: AppColors.textPrimary,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          backgroundColor: AppColors.tableHeaderBg,
                          side: const BorderSide(color: AppColors.border),
                        ),
                      if (canClear)
                        TextButton(
                          onPressed: _clearAll,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text('Clear filters', style: link),
                        ),
                    ],
                  ),
                ),
                if (canExport)
                  TextButton.icon(
                    onPressed: _exporting
                        ? null
                        : () => _export(server, columns),
                    icon: _exporting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.file_download_outlined, size: 18),
                    label: Text('Export to Excel', style: link),
                  ),
              ],
            ),
          ),
        // Reserved height, so rows don't jump when a request starts.
        SizedBox(
          height: 2,
          child: server.loading ? const LinearProgressIndicator() : null,
        ),
      ],
    );
  }

  Future<void> _export(
    ServerListController<T> server,
    List<UniversalListColumn<T>> columns,
  ) async {
    setState(() => _exporting = true);
    try {
      await server.exportExcel(widget.exportName!, [
        for (final c in columns)
          if (c.filterKey != null) c.filterKey!,
      ]);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('Could not export the list: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

/// A full-width message under a server table's header, with an optional
/// action ("Retry").
class _ServerMessageRow extends StatelessWidget {
  const _ServerMessageRow({required this.text, this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(
      color: AppColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(text, style: style),
          if (action != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                action!,
                style: style.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The row a list table shows under its header when its column filters
/// leave no rows: "No rows match the filters", and "Clear all" when
/// [onClearAll] is set. The header (and its filter icons) stays, so the
/// user can change the filter.
class TableEmptyFilterMessage extends StatelessWidget {
  final VoidCallback? onClearAll;

  const TableEmptyFilterMessage({super.key, this.onClearAll});

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.tableData.copyWith(
      color: AppColors.textSecondary,
    );
    final clear = onClearAll;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text('No rows match the filters', style: style),
          if (clear != null)
            TextButton(
              onPressed: clear,
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Clear all',
                style: style.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A table's active column filters, one chip each ("Buyer: Redtape ✕"),
/// and "Clear all" — shown above the header by every list table.
class TableFilterChips extends StatelessWidget {
  /// The columns' header labels, by column index.
  final List<String> columnLabels;

  /// The active filters: column index → the values kept.
  final Map<int, Set<String>> activeFilters;

  /// A chip's ✕: drop that column's filter.
  final void Function(int column) onRemove;

  /// "Clear all": every column filter (and the sort).
  final VoidCallback onClearAll;

  const TableFilterChips({
    super.key,
    required this.columnLabels,
    required this.activeFilters,
    required this.onRemove,
    required this.onClearAll,
  });

  /// The chip bar, or null when no column filter is on.
  static TableFilterChips? orNull({
    required List<String> columnLabels,
    required Map<int, Set<String>> activeFilters,
    required void Function(int column) onRemove,
    required VoidCallback onClearAll,
  }) {
    final any = activeFilters.keys.any(
      (k) => k >= 0 && k < columnLabels.length,
    );
    if (!any) return null;
    return TableFilterChips(
      columnLabels: columnLabels,
      activeFilters: activeFilters,
      onRemove: onRemove,
      onClearAll: onClearAll,
    );
  }

  /// A chip's values: the first two, then how many more ("A, B +3"); an
  /// empty cell is "(Blanks)".
  static String _values(Set<String> values) {
    final list = [for (final v in values) v.isEmpty ? '(Blanks)' : v]..sort();
    if (list.length <= 2) return list.join(', ');
    return '${list.take(2).join(', ')} +${list.length - 2}';
  }

  @override
  Widget build(BuildContext context) {
    final columns = [
      for (final k in activeFilters.keys)
        if (k >= 0 && k < columnLabels.length) k,
    ]..sort();
    if (columns.isEmpty) return const SizedBox.shrink();
    final chips = [
      for (final k in columns)
        (
          label:
              '${columnLabels[k].replaceAll('\n', ' ').trim()}: '
              '${_values(activeFilters[k]!)}',
          onRemove: () => onRemove(k),
        ),
    ];
    final style = AppTextStyles.tableData.copyWith(
      fontSize: 12,
      color: AppColors.textPrimary,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final chip in chips)
            InputChip(
              label: Text(chip.label, style: style),
              onDeleted: chip.onRemove,
              deleteButtonTooltipMessage: 'Remove filter',
              deleteIconColor: AppColors.textPrimary,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              backgroundColor: AppColors.tableHeaderBg,
              side: const BorderSide(color: AppColors.border),
            ),
          TextButton(
            onPressed: onClearAll,
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              'Clear all',
              style: style.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a table shows of the rows its column filters and sort keep
/// ([tablePageSlice]): the rows, the SL of the first one, and the pager.
class TablePageSlice<R> {
  final List<R> rows;

  /// The SL number of [rows]' first row.
  final int firstSerial;

  /// The pager row (with "Showing 1–10 of 29 (filtered from 85)" while the
  /// table pages a filtered result itself); null without a [TablePager] or
  /// when there is nothing to page.
  final Widget? footer;

  const TablePageSlice({
    required this.rows,
    required this.firstSerial,
    required this.footer,
  });
}

/// The page of [matched] (the rows a table's column filters and sort keep)
/// that the table shows, shared by the list tables.
///
/// With a [pager] and a column filter or sort on ([columnOperation]) over
/// the whole list ([usesAllRows]), the table pages [matched] itself:
/// [pager]'s page size, from its own page [ownPage] (clamped), SL from 1,
/// and a pager over the result with how many rows it has ([filtered]: "of
/// [unfilteredCount]" as well). With a [pager] and nothing on, [matched] is
/// the page's own page: SL continues from [pager]'s page and the pager is
/// the page's. Without a [pager], [matched] is shown whole, numbered from
/// [serialStart] (or from 1 when it is every match of the whole list).
///
/// [pageFiltered] says the page's own search box / filter bar already
/// narrowed the list it handed over, from [pageUnfilteredCount] rows; the
/// pager's "(filtered from M)" then counts from there.
TablePageSlice<R> tablePageSlice<R>({
  required List<R> matched,
  required bool columnOperation,
  required bool filtered,
  required int unfilteredCount,
  required bool usesAllRows,
  required TablePager? pager,
  required int ownPage,
  required ValueChanged<int> onOwnPageChanged,
  required TextStyle summaryStyle,
  int serialStart = 0,
  bool pageFiltered = false,
  int? pageUnfilteredCount,
}) {
  // "Showing 1–10 of 23 (filtered from 85)": [total] rows after every
  // filter; "filtered from" only while something narrows the list.
  String showing(int first, int count, int total, bool narrowed) {
    final shown = total == 0
        ? 'Showing 0 of 0'
        : 'Showing $first–${first + count - 1} of $total';
    if (!narrowed) return shown;
    final from = pageFiltered && pageUnfilteredCount != null
        ? pageUnfilteredCount
        : unfilteredCount;
    return from == total ? shown : '$shown (filtered from $from)';
  }

  // The table pages a filtered/sorted result itself only when it has the
  // whole list; with just the current page there is nothing more to page.
  final ownPaging = pager != null && columnOperation && usesAllRows;
  if (!ownPaging) {
    final int firstSerial;
    if (pager != null) {
      firstSerial = (pager.page - 1) * pager.pageSize + 1;
    } else if (columnOperation && usesAllRows) {
      firstSerial = 1; // every match, from the first
    } else {
      firstSerial = serialStart + 1;
    }
    // The page's own pages: the count is known when it handed over the
    // whole (search-filtered) list as allRows.
    final summary = pager != null && usesAllRows
        ? showing(firstSerial, matched.length, unfilteredCount, pageFiltered)
        : null;
    return TablePageSlice(
      rows: matched,
      firstSerial: firstSerial,
      footer: pager != null && (pager.pageCount > 1 || summary != null)
          ? _TablePagerBar(
              summary: summary,
              summaryStyle: summaryStyle,
              page: pager.page,
              pageCount: pager.pageCount,
              onPageChanged: pager.onPageChanged,
            )
          : null,
    );
  }
  final size = pager.pageSize < 1 ? 1 : pager.pageSize;
  final pageCount = matched.isEmpty ? 1 : (matched.length / size).ceil();
  final page = ownPage.clamp(1, pageCount);
  final first = (page - 1) * size;
  final rows = matched.sublist(first, (first + size).clamp(0, matched.length));
  return TablePageSlice(
    rows: rows,
    firstSerial: first + 1,
    footer: _TablePagerBar(
      summary: showing(
        first + 1,
        rows.length,
        matched.length,
        filtered || pageFiltered,
      ),
      summaryStyle: summaryStyle,
      page: page,
      pageCount: pageCount,
      onPageChanged: onOwnPageChanged,
    ),
  );
}

/// [UniversalTableWidget]'s pager row: how many rows a filtered result has
/// on the left (when [summary] is set), the page buttons on the right.
class _TablePagerBar extends StatelessWidget {
  final String? summary;
  final TextStyle summaryStyle;
  final int page;
  final int pageCount;
  final ValueChanged<int> onPageChanged;

  const _TablePagerBar({
    required this.summary,
    required this.summaryStyle,
    required this.page,
    required this.pageCount,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Row(
      children: [
        Expanded(
          child: summary == null
              ? const SizedBox.shrink()
              : Text(summary!, style: summaryStyle),
        ),
        if (pageCount > 1)
          PaginationWidget(
            currentPage: page,
            totalPages: pageCount,
            onPageChanged: onPageChanged,
          ),
      ],
    ),
  );
}

/// A row whose cells stretch to the tallest one when [fit] is set.
/// The text (I-beam) cursor over a whole plain-text cell when [on].
Widget _cellCursor(bool on, Widget cell, {MouseCursor? cursor}) {
  if (cursor != null) return MouseRegion(cursor: cursor, child: cell);
  return on ? MouseRegion(cursor: SystemMouseCursors.text, child: cell) : cell;
}

Widget _fitRow(bool fit, Widget row) => fit ? IntrinsicHeight(child: row) : row;

Widget _columnSlot(
  _ColumnSpec column,
  bool fitsFlex,
  Widget child, {
  bool showLeftBorder = true,
}) {
  final bordered = Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: showLeftBorder
        ? const BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.border)),
          )
        : null,
    child: child,
  );
  return fitsFlex
      ? Expanded(flex: column.width.round(), child: bordered)
      : SizedBox(width: column.width, child: bordered);
}

class _HeaderRow extends StatelessWidget {
  final List<_ColumnSpec> columns;
  final bool fitsFlex;
  final List<OrderRow> allRows;

  /// A column's filter values (cascading: only what the other filters
  /// leave); [allRows]' values when null.
  final List<String> Function(int column)? valuesFor;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;
  final void Function(int columnIndex, bool ascending) onSort;
  final void Function(int columnIndex, Set<String> values) onFilterApply;
  final void Function(int columnIndex) onClear;

  const _HeaderRow({
    required this.columns,
    required this.fitsFlex,
    required this.allRows,
    this.valuesFor,
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _obHeaderHeight,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _columnSlot(
              columns[i],
              fitsFlex,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Expanded(child: _OrderBookHeaderLabel(column: columns[i])),
                    if (columns[i].hasFilter)
                      ColumnFilterButton(
                        values:
                            valuesFor?.call(i) ??
                            _distinctValues(columns[i], allRows),
                        selected: activeFilters[i],
                        iconColor: _orderBookTableTextColor,
                        active:
                            activeFilters.containsKey(i) ||
                            sortColumnIndex == i,
                        onSort: (ascending) => onSort(i, ascending),
                        onApply: (values) => onFilterApply(i, values),
                        onClear: () => onClear(i),
                      ),
                  ],
                ),
              ),
              showLeftBorder: i > 0,
            ),
        ],
      ),
    );
  }
}

// orderbook table header
class _OrderBookHeaderLabel extends StatelessWidget {
  final _ColumnSpec column;

  const _OrderBookHeaderLabel({required this.column});

  @override
  Widget build(BuildContext context) {
    final headerStyle = Responsive.tableHeaderText(
      context,
      AppTextStyles.tableHeader.copyWith(
        color: _orderBookTableTextColor,
        fontWeight: FontWeight.w600,
      ),
    );

    if (column.label != 'Health\n(Risk Score)') {
      return Text(
        column.label,
        style: headerStyle,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Health', style: headerStyle),
        SizedBox(
          width: 58,
          height: 12,
          child: Text(
            '(Risk Score)',
            style: Responsive.tableHeaderSubText(
              context,
              headerStyle.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                height: 1.2,
                letterSpacing: 0,
              ),
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.clip,
          ),
        ),
      ],
    );
  }
}

/// Pulls the digits out of a formatted Order Qty cell (e.g. `25,000 PCs`).
int _parseQuantity(String value) {
  final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return 0;
  return int.tryParse(digits) ?? 0;
}

/// How many PO numbers a PO cell lists (`—` and blanks count as none).
int _parsePoCount(String value) {
  return value
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty && part != '—')
      .length;
}

/// How many different styles a set of rows covers, counted the way the PO
/// column counts POs (— and blanks count as none).
int _distinctStyleCount(List<OrderRow> rows) {
  final styles = <String>{};
  for (final row in rows) {
    for (final part in row.style.split(',')) {
      final value = part.trim();
      if (value.isNotEmpty && value != '—') {
        styles.add(value.toLowerCase());
      }
    }
  }
  return styles.length;
}

String _formatTotalQuantity(int quantity) {
  final formatted = quantity.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (match) => ',',
  );
  return '$formatted PCs';
}

/// The table's closing summary row: a `Total` label, the summed Order Qty
/// of the rows on screen, and the PO and style counts of [countRows] —
/// the whole list, not just this page.
class _TotalRow extends StatelessWidget {
  final List<OrderRow> rows;

  /// What the PO and style counts cover; the whole list where the table is
  /// paginated.
  final List<OrderRow> countRows;
  final bool fitsFlex;

  const _TotalRow({
    required this.rows,
    required this.countRows,
    required this.fitsFlex,
  });

  @override
  Widget build(BuildContext context) {
    final columns = _columnsFor(context);
    final total = rows.fold<int>(
      0,
      (sum, row) => sum + _parseQuantity(row.orderQty),
    );
    final poCount = countRows.fold<int>(
      0,
      (sum, row) => sum + _parsePoCount(row.po),
    );
    final styleCount = _distinctStyleCount(countRows);
    final style = _orderBookDataTextStyle(
      context,
    ).copyWith(fontWeight: FontWeight.w700, color: _orderBookTableTextColor);

    return Container(
      height: _obRowHeight,
      decoration: const BoxDecoration(
        color: Color(0xFFF5F6F8),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _columnSlot(
              columns[i],
              fitsFlex,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                child: Align(
                  alignment: Alignment.center,
                  child: i == 0
                      ? Text('Total', style: style)
                      : columns[i].label == 'Style'
                      ? _EllipsisCell(
                          '$styleCount '
                          '${styleCount == 1 ? 'Style' : 'Styles'}',
                          style: style,
                        )
                      : columns[i].label == 'PO'
                      ? _EllipsisCell(
                          '$poCount ${poCount == 1 ? 'PO' : 'POs'}',
                          style: style,
                        )
                      : columns[i].label == 'Order Qty'
                      ? _EllipsisCell(_formatTotalQuantity(total), style: style)
                      : const SizedBox.shrink(),
                ),
              ),
              showLeftBorder: i != 0,
            ),
        ],
      ),
    );
  }
}

class _DataRow extends StatelessWidget {
  final OrderRow row;
  final int serial;
  final bool fitsFlex;
  final void Function(OrderRow row, RowAction action)? onAction;
  final void Function(OrderRow row)? onOanTap;
  final void Function(OrderRow row)? onRowTap;
  final void Function(OrderRow row)? onPoTap;
  // constructor:

  const _DataRow({
    required this.row,
    required this.serial,
    required this.fitsFlex,
    required this.onAction,
    this.onOanTap,
    this.onRowTap,
    this.onPoTap,
  });

  @override
  Widget build(BuildContext context) {
    final tdStyle = _orderBookDataTextStyle(context);
    final all = _columnsFor(context);
    final columns = all.sublist(1); // data columns; index 0 is SL

    return InkWell(
      onTap: onRowTap == null
          ? null
          : () {
              if (_linkTapHandled) return; // the click was on a link
              onRowTap!(row);
            },
      child: Container(
        height: _obRowHeight,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _columnSlot(
              all[0],
              fitsFlex,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Align(
                  alignment: Alignment.center,
                  child: Text(
                    serial.toString().padLeft(2, '0'),
                    style: tdStyle,
                    maxLines: 1,
                  ),
                ),
              ),
              showLeftBorder: false,
            ),
            _cell(
              columns[0],
              _LinkText(
                row.csNumber,
                color: _orderBookLinkColor,
                onTap: onOanTap != null
                    ? () => onOanTap!(row)
                    : onAction == null
                    ? null
                    : () => onAction!(row, RowAction.viewPo),
              ),
            ),
            _cell(
              columns[1],
              _EllipsisCell(
                row.buyer,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[2],
              _EllipsisCell(
                row.brand,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[3],
              _StyleCell(
                imageUrl: row.styleImage,
                text: row.style,
                style: tdStyle,
                aiExtractedBy: row.aiExtractedBy,
                aiExtractedAt: row.aiExtractedAt,
              ),
            ),
            _cell(
              columns[4],
              _PoCell(
                po: row.po,
                onTap: row.po == '—'
                    ? null
                    : onPoTap != null
                    ? () => onPoTap!(row)
                    : onAction == null
                    ? null
                    : () => onAction!(row, RowAction.viewPo),
              ),
            ),
            _cell(
              columns[5],
              _EllipsisCell(
                row.orderQty,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[6],
              _EllipsisCell(
                row.shipDate,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[7],
              _EllipsisCell(
                row.pcdDate,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[8],
              _EllipsisCell(
                row.factory,
                style: tdStyle,
                selectable: true,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(
              columns[9],
              row.healthStatus == null
                  ? Text('—', style: tdStyle, textAlign: TextAlign.center)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _HealthBadge(
                        status: row.healthStatus!,
                        score: row.healthScore ?? 0,
                      ),
                    ),
              alignment: Alignment.center,
            ),
            _cell(
              columns[10],
              row.currentStage == null
                  ? Text('—', style: tdStyle, textAlign: TextAlign.center)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _StageBadge(stage: row.currentStage!),
                    ),
              alignment: Alignment.center,
            ),
            _cell(
              columns[11],
              _EllipsisCell(
                row.alert,
                style: tdStyle,
                maxLines: 2,
                textAlign: TextAlign.left,
              ),
            ),
            _cell(columns[12], _LinkText(row.tna, color: _orderBookLinkColor)),
            _cell(
              columns[13],
              row.priority == null
                  ? Text('—', style: tdStyle, textAlign: TextAlign.center)
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _PriorityBadge(priority: row.priority!),
                    ),
              alignment: Alignment.center,
            ),
            _cell(
              columns[14],
              RowActionMenuButton(
                showOrderActions: true,
                onSelected: (action) => onAction?.call(row, action),
              ),
              alignment: Alignment.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell(
    _ColumnSpec col,
    Widget child, {
    AlignmentGeometry alignment = Alignment.centerLeft,
  }) {
    return _columnSlot(
      col,
      fitsFlex,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Align(alignment: alignment, child: child),
      ),
      showLeftBorder:
          true, // SL is always the first column, so this is never first
    );
  }
}

/// Style cell: small garment thumbnail + up to two lines of style text.
class _StyleCell extends StatelessWidget {
  final String? imageUrl;
  final String text;
  final TextStyle style;

  /// See [OrderRow.aiExtractedBy]: non-null adds a small "AI" chip whose
  /// tooltip names who ran Auto Extract.
  final String? aiExtractedBy;
  final DateTime? aiExtractedAt;

  const _StyleCell({
    required this.imageUrl,
    required this.text,
    required this.style,
    this.aiExtractedBy,
    this.aiExtractedAt,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;
    final placeholder = Container(
      width: 28,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.tableHeaderBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Icon(
        Icons.checkroom_outlined,
        size: 16,
        color: AppColors.textSecondary,
      ),
    );
    return Tooltip(
      message: text,
      constraints: const BoxConstraints(maxWidth: 320),
      textAlign: TextAlign.left,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: hasImage
                ? Image.network(
                    imageUrl!,
                    width: 28,
                    height: 36,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  )
                : placeholder,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: style,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (aiExtractedBy != null) ...[
            const SizedBox(width: 4),
            AiExtractedChip(
              extractedBy: aiExtractedBy!,
              uploadedAt: aiExtractedAt,
            ),
          ],
        ],
      ),
    );
  }
}

/// A small "AI" chip marking an order filled from a PO sheet by Auto
/// Extract; hovering it names the user who ran it and when the PO sheet was
/// uploaded.
class AiExtractedChip extends StatelessWidget {
  final String extractedBy;
  final DateTime? uploadedAt;

  const AiExtractedChip({
    super.key,
    required this.extractedBy,
    this.uploadedAt,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'AI Created',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFEDE7FF),
          borderRadius: BorderRadius.circular(4),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 10, color: Color(0xFF6B4EFF)),
            SizedBox(width: 2),
            Text(
              'AI',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFF6B4EFF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single-line table cell that truncates with `…` when the column is too
/// narrow and shows the full text on hover. Used everywhere the Order Book
/// table can run out of room, since the table flexes instead of scrolling.
class _EllipsisCell extends StatelessWidget {
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  final bool selectable;
  final int maxLines;

  const _EllipsisCell(
    this.text, {
    required this.style,
    this.textAlign = TextAlign.center,
    this.selectable = false,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: text,
      constraints: const BoxConstraints(maxWidth: 320),
      textAlign: TextAlign.left,
      child: selectable
          ? SelectableOverflowText(text, style: style, textAlign: textAlign)
          : Text(
              text,
              style: style,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
            ),
    );
  }
}

/// PO cell: shows only the first PO number, with a trailing `...` when the
/// order carries more. Hovering reveals the full list in a tooltip.
class _PoCell extends StatelessWidget {
  final String po;
  final VoidCallback? onTap;

  const _PoCell({required this.po, this.onTap});

  @override
  Widget build(BuildContext context) {
    final numbers = po
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();

    if (numbers.length <= 1) {
      return _LinkText(po, color: _orderBookLinkColor, onTap: onTap);
    }

    return Tooltip(
      message: numbers.join('\n'),
      constraints: const BoxConstraints(maxWidth: 320),
      textAlign: TextAlign.left,
      child: _LinkText(
        '${numbers.first}...',
        color: _orderBookLinkColor,
        onTap: onTap,
      ),
    );
  }
}

/// Set while a click on a link is being handled. The link listens to raw
/// pointer events and doesn't join the gesture arena, so the row's own tap
/// also fires for the same click; the row checks this flag and skips it.
bool _linkTapHandled = false;

class _LinkText extends StatelessWidget {
  final String text;
  final Color? color;
  final VoidCallback? onTap;

  const _LinkText(this.text, {this.color, this.onTap});

  @override
  Widget build(BuildContext context) {
    final linkColor = color ?? _orderBookTableTextColor;
    final style = _orderBookDataTextStyle(context).copyWith(
      color: linkColor,
      decoration: text == '—' ? TextDecoration.none : TextDecoration.underline,
      decorationColor: linkColor,
    );
    if (onTap == null) return SelectableOverflowText(text, style: style);
    // Clickable and copyable: a raw pointer listener opens the link on a
    // plain click (a drag selects), and the selection style keeps the hand
    // cursor instead of the text cursor.
    Offset? downAt;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => downAt = e.position,
      onPointerUp: (e) {
        final start = downAt;
        downAt = null;
        if (start != null && (e.position - start).distance < 4) {
          _linkTapHandled = true;
          // Clear it once this pointer event has been fully dispatched, so
          // it can never swallow a later row click.
          scheduleMicrotask(() => _linkTapHandled = false);
          onTap!();
        }
      },
      child: DefaultSelectionStyle(
        mouseCursor: SystemMouseCursors.click,
        child: Text(
          text,
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final Color bgColor;
  final Color textColor;
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry padding;

  const _Badge({
    required this.bgColor,
    required this.textColor,
    required this.child,
    this.width,
    this.height,
    this.padding = const EdgeInsets.all(6),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: padding,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(4),
      ),
      child: IconTheme.merge(
        data: IconThemeData(color: textColor),
        child: DefaultTextStyle.merge(
          style: AppTextStyles.badgeText.copyWith(color: textColor),
          child: child,
        ),
      ),
    );
  }
}

class _HealthBadge extends StatelessWidget {
  final HealthStatus status;
  final int score;

  const _HealthBadge({required this.status, required this.score});

  @override
  Widget build(BuildContext context) {
    return _Badge(
      bgColor: status.bgColor,
      textColor: status.textColor,
      width: 58,
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            '$score',
            textAlign: TextAlign.center,
            style: Responsive.tableBadgeText(
              context,
              AppTextStyles.badgeText.copyWith(
                color: status.textColor,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            status.label,
            textAlign: TextAlign.center,
            style: Responsive.tableBadgeText(
              context,
              AppTextStyles.badgeText.copyWith(
                color: status.textColor,
                fontSize: 10,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _StageBadge extends StatelessWidget {
  final OrderStage stage;

  const _StageBadge({required this.stage});

  @override
  Widget build(BuildContext context) {
    final isFabricInHouse = stage == OrderStage.fabricInHouse;
    final stageTextStyle = Responsive.tableBadgeText(
      context,
      AppTextStyles.statusPillText.copyWith(
        color: stage.textColor,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        height: 1,
        letterSpacing: 0,
      ),
    );
    return _Badge(
      bgColor: stage.bgColor,
      textColor: stage.textColor,
      width: 80,
      height: isFabricInHouse ? 36 : 26,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(stage.iconAsset, width: 14, height: 14),
            const SizedBox(width: 4),
            if (isFabricInHouse)
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Fabric', style: stageTextStyle),
                  const SizedBox(height: 2),
                  Text('In-house', style: stageTextStyle),
                ],
              )
            else
              Text(
                stage.label,
                textAlign: TextAlign.center,
                style: stageTextStyle,
                maxLines: 1,
                overflow: TextOverflow.clip,
              ),
          ],
        ),
      ),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  final OrderPriority priority;

  const _PriorityBadge({required this.priority});

  @override
  Widget build(BuildContext context) {
    return _Badge(
      bgColor: priority.bgColor,
      textColor: priority.textColor,
      width: 60,
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: Text(
        priority.label,
        textAlign: TextAlign.center,
        style: Responsive.tableBadgeText(
          context,
          AppTextStyles.statusPillText.copyWith(
            color: priority.textColor,
            fontSize: 12,
            fontWeight: FontWeight.w500,
            height: 1,
          ),
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// TNA TABLE (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _TnaColumnSpec {
  final String label;
  final double width;
  final bool hasFilter;
  final String Function(TnaRow row)? valueOf;

  const _TnaColumnSpec(
    this.label,
    this.width, {
    this.hasFilter = true,
    this.valueOf,
  });
}

String _tnaValueId(TnaRow r) => r.id;
String _tnaValueOan(TnaRow r) => r.oan;
String _tnaValueBuyer(TnaRow r) => r.buyer;
String _tnaValueStyle(TnaRow r) => r.style;
String _tnaValuePoNumber(TnaRow r) => r.poNumber;
String _tnaValueOrderQty(TnaRow r) => r.orderQty;
String _tnaValuePcdDate(TnaRow r) => r.pcdDate;
String _tnaValueShipDate(TnaRow r) => r.shipDate;
String _tnaValueSample(TnaRow r) => r.sample?.label ?? '-';
String _tnaValueFabric(TnaRow r) => r.fabric?.label ?? '-';
String _tnaValueStitchingTrim(TnaRow r) => r.stitchingTrim?.label ?? '-';
String _tnaValueFinishingTrim(TnaRow r) => r.finishingTrim?.label ?? '-';
String _tnaValueFileApprovals(TnaRow r) => r.fileApprovals?.label ?? '-';
String _tnaValueRisk(TnaRow r) => r.risk?.label ?? '-';

const List<_TnaColumnSpec> _tnaColumns = [
  _TnaColumnSpec('SL', 40, hasFilter: false),
  _TnaColumnSpec('ID', 90, valueOf: _tnaValueId),
  _TnaColumnSpec('CS Number', 80, valueOf: _tnaValueOan),
  _TnaColumnSpec('Buyer', 100, valueOf: _tnaValueBuyer),
  _TnaColumnSpec('Style', 90, valueOf: _tnaValueStyle),
  _TnaColumnSpec('PO Number', 110, valueOf: _tnaValuePoNumber),
  _TnaColumnSpec('Order Qty', 100, valueOf: _tnaValueOrderQty),
  _TnaColumnSpec('PCD Date', 110, valueOf: _tnaValuePcdDate),
  _TnaColumnSpec('Ship date', 110, valueOf: _tnaValueShipDate),
  _TnaColumnSpec('Sample', 90, valueOf: _tnaValueSample),
  _TnaColumnSpec('Fabric', 90, valueOf: _tnaValueFabric),
  _TnaColumnSpec('Stitching Trim', 120, valueOf: _tnaValueStitchingTrim),
  _TnaColumnSpec('Finishing Trim', 120, valueOf: _tnaValueFinishingTrim),
  _TnaColumnSpec('File & Approvals', 140, valueOf: _tnaValueFileApprovals),
  _TnaColumnSpec('Risk', 80, valueOf: _tnaValueRisk),
];

List<_TnaColumnSpec> _getTnaColumns(BuildContext context) {
  if (Responsive.isLaptop(context)) {
    return [
      _TnaColumnSpec('#', 24, hasFilter: false),
      _TnaColumnSpec('ID', 58, valueOf: _tnaValueId),
      _TnaColumnSpec('OAN', 50, valueOf: _tnaValueOan),
      _TnaColumnSpec('Buyer', 65, valueOf: _tnaValueBuyer),
      _TnaColumnSpec('Style', 60, valueOf: _tnaValueStyle),
      _TnaColumnSpec('PO Number', 80, valueOf: _tnaValuePoNumber),
      _TnaColumnSpec('Order Qty', 75, valueOf: _tnaValueOrderQty),
      _TnaColumnSpec('PCD Date', 72, valueOf: _tnaValuePcdDate),
      _TnaColumnSpec('Ship date', 72, valueOf: _tnaValueShipDate),
      _TnaColumnSpec('Sample', 70, valueOf: _tnaValueSample),
      _TnaColumnSpec('Fabric', 70, valueOf: _tnaValueFabric),
      _TnaColumnSpec('Stitching Trim', 70, valueOf: _tnaValueStitchingTrim),
      _TnaColumnSpec('Finishing Trim', 70, valueOf: _tnaValueFinishingTrim),
      _TnaColumnSpec('File & Approvals', 70, valueOf: _tnaValueFileApprovals),
      _TnaColumnSpec('Risk', 55, valueOf: _tnaValueRisk),
    ];
  }

  return _tnaColumns;
}

List<String> _tnaDistinctValues(_TnaColumnSpec column, List<TnaRow> rows) {
  final valueOf = column.valueOf;

  if (valueOf == null) {
    return const [];
  }

  final seen = <String>{};
  final result = <String>[];

  for (final row in rows) {
    final value = valueOf(row);

    if (seen.add(value)) {
      result.add(value);
    }
  }

  return result;
}

class TnaTableWidget extends StatefulWidget {
  final String pageKey;
  final List<TnaRow> rows;
  final void Function(TnaRow row)? onRowTap;
  final int serialStart;

  const TnaTableWidget({
    super.key,
    required this.pageKey,
    required this.rows,
    this.onRowTap,
    this.serialStart = 0,
  });

  @override
  State<TnaTableWidget> createState() => _TnaTableWidgetState();
}

class _TnaTableWidgetState extends State<TnaTableWidget> {
  late Map<int, Set<String>> _activeFilters;

  int? _sortColumnIndex;
  bool _sortAscending = true;

  final ScrollController _horizontalScrollController = ScrollController();

  double _totalWidth(List<_TnaColumnSpec> columns) {
    return columns.fold(0, (sum, column) => sum + column.width);
  }

  @override
  void initState() {
    super.initState();

    _activeFilters = Map.of(TableFilterStore.getFilters(widget.pageKey));

    final sort = TableFilterStore.getSort(widget.pageKey);

    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
  }

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  List<TnaRow> get _visibleRows {
    var result = widget.rows.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _tnaColumns[entry.key].valueOf!;

        if (!entry.value.contains(valueOf(row))) {
          return false;
        }
      }

      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;

    if (sortIndex != null) {
      final valueOf = _tnaColumns[sortIndex].valueOf!;

      result.sort((a, b) {
        final cmp = valueOf(
          a,
        ).toLowerCase().compareTo(valueOf(b).toLowerCase());

        return _sortAscending ? cmp : -cmp;
      });
    }

    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
    });

    TableFilterStore.setSort(widget.pageKey, columnIndex, ascending);
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _tnaDistinctValues(_tnaColumns[columnIndex], widget.rows);

    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
    });

    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);

      if (_sortColumnIndex == columnIndex) {
        _sortColumnIndex = null;
      }
    });

    TableFilterStore.setFilters(widget.pageKey, _activeFilters);

    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(widget.pageKey, null, _sortAscending);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visibleRows;
    final columns = _getTnaColumns(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = _totalWidth(columns);

        final fitsFlex = constraints.maxWidth >= tableWidth;

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TnaHeaderRow(
              columns: columns,
              fitsFlex: fitsFlex,
              allRows: widget.rows,
              activeFilters: _activeFilters,
              sortColumnIndex: _sortColumnIndex,
              onSort: _applySort,
              onFilterApply: _applyFilter,
              onClear: _clearColumn,
            ),
            for (var i = 0; i < rows.length; i++)
              _TnaDataRow(
                columns: columns,
                rowNumber: widget.serialStart + i + 1,
                row: rows[i],
                fitsFlex: fitsFlex,
                onTap: widget.onRowTap == null
                    ? null
                    : () => widget.onRowTap!(rows[i]),
              ),
          ],
        );

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              left: BorderSide(color: AppColors.border),
              top: BorderSide(color: AppColors.border),
              right: BorderSide(color: AppColors.border),
              bottom: BorderSide(color: AppColors.border),
            ),
          ),
          child: fitsFlex
              ? table
              : Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: tableWidth, child: table),
                  ),
                ),
        );
      },
    );
  }
}

Widget _tnaColumnSlot(
  _TnaColumnSpec column,
  bool fitsFlex,
  Widget child, {
  bool showLeftBorder = true,
}) {
  final bordered = Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: showLeftBorder
        ? const BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.border)),
          )
        : null,
    child: child,
  );

  return fitsFlex
      ? Expanded(flex: column.width.round(), child: bordered)
      : SizedBox(width: column.width, child: bordered);
}

class _TnaHeaderRow extends StatelessWidget {
  final List<_TnaColumnSpec> columns;
  final bool fitsFlex;
  final List<TnaRow> allRows;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;

  final void Function(int columnIndex, bool ascending) onSort;

  final void Function(int columnIndex, Set<String> values) onFilterApply;

  final void Function(int columnIndex) onClear;

  const _TnaHeaderRow({
    required this.columns,
    required this.fitsFlex,
    required this.allRows,
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);
    return Container(
      height: 48,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _tnaColumnSlot(
              columns[i],
              fitsFlex,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        columns[i].label,
                        style: AppTextStyles.tableHeader.copyWith(
                          fontSize: isLaptop ? 11 : 14,
                          fontWeight: isLaptop
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: const Color(0xFF3E3E3E),
                          height: 1.2,
                        ),
                        textAlign: columns[i].hasFilter
                            ? TextAlign.start
                            : TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (columns[i].hasFilter)
                      ColumnFilterButton(
                        values: _tnaDistinctValues(columns[i], allRows),
                        selected: activeFilters[i],
                        active:
                            activeFilters.containsKey(i) ||
                            sortColumnIndex == i,
                        onSort: (ascending) => onSort(i, ascending),
                        onApply: (values) => onFilterApply(i, values),
                        onClear: () => onClear(i),
                      ),
                  ],
                ),
              ),
              showLeftBorder: i > 0,
            ),
        ],
      ),
    );
  }
}

class _TnaDataRow extends StatelessWidget {
  final List<_TnaColumnSpec> columns;
  final int rowNumber;
  final TnaRow row;
  final bool fitsFlex;
  final VoidCallback? onTap;

  const _TnaDataRow({
    required this.columns,
    required this.rowNumber,
    required this.row,
    required this.fitsFlex,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);
    final textStyle = _costSheetRowTextStyle.copyWith(
      fontSize: isLaptop ? 11 : 14,
      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
    );
    final linkStyle = textStyle.copyWith(
      color: _orderBookLinkColor,
      decoration: TextDecoration.underline,
      decorationColor: _orderBookLinkColor,
    );
    // Blue + underline for real values; a bare "-" stays plain.
    TextStyle linkFor(String v) => v == '-' ? textStyle : linkStyle;

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cell(
                columns[0],
                Text(rowNumber.toString().padLeft(2, '0'), style: textStyle),
                alignment: Alignment.center,
              ),
              _cell(columns[1], Text(row.id, style: linkFor(row.id))),
              _cell(columns[2], Text(row.oan, style: linkFor(row.oan))),
              _cell(columns[3], Text(row.buyer, style: textStyle)),
              _cell(
                columns[4],
                _CostSheetStyleCell(
                  style: row.style,
                  imageUrl: row.styleImage,
                  isLaptop: isLaptop,
                ),
              ),
              _cell(
                columns[5],
                Text(row.poNumber, style: linkFor(row.poNumber)),
              ),
              _cell(columns[6], Text(row.orderQty, style: textStyle)),
              _cell(columns[7], Text(row.pcdDate, style: textStyle)),
              _cell(columns[8], Text(row.shipDate, style: textStyle)),
              _cell(
                columns[9],
                _tnaProgressOrDash(row.sample, isLaptop),
                alignment: Alignment.center,
              ),
              _cell(
                columns[10],
                _tnaProgressOrDash(row.fabric, isLaptop),
                alignment: Alignment.center,
              ),
              _cell(
                columns[11],
                _tnaProgressOrDash(row.stitchingTrim, isLaptop),
                alignment: Alignment.center,
              ),
              _cell(
                columns[12],
                _tnaProgressOrDash(row.finishingTrim, isLaptop),
                alignment: Alignment.center,
              ),
              _cell(
                columns[13],
                _tnaProgressOrDash(row.fileApprovals, isLaptop),
                alignment: Alignment.center,
              ),
              _cell(
                columns[14],
                _TnaRiskPill(risk: row.risk, isLaptop: isLaptop),
                alignment: Alignment.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cell(
    _TnaColumnSpec col,
    Widget child, {
    AlignmentGeometry alignment = Alignment.centerLeft,
  }) {
    final columnIndex = columns.indexOf(col);

    return _tnaColumnSlot(
      col,
      fitsFlex,
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Align(alignment: alignment, child: child),
      ),
      showLeftBorder: columnIndex > 0,
    );
  }
}

/// Solid Low / Medium / High risk pill (white text), or "-" when unknown.
class _TnaRiskPill extends StatelessWidget {
  final OrderPriority? risk;
  final bool isLaptop;

  const _TnaRiskPill({required this.risk, required this.isLaptop});

  @override
  Widget build(BuildContext context) {
    final value = risk;
    if (value == null) {
      return Text(
        '-',
        style: AppTextStyles.tableData.copyWith(fontSize: isLaptop ? 11 : 14),
      );
    }
    return Container(
      width: isLaptop ? 48 : 60,
      height: isLaptop ? 18 : 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: value.solidColor,
        borderRadius: BorderRadius.circular(2),
      ),
      child: Text(
        value.label,
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: isLaptop ? 10 : 12,
          fontWeight: FontWeight.w500,
          height: 1,
        ),
      ),
    );
  }
}

/// A card's progress bar, or "-" when the card has no items.
Widget _tnaProgressOrDash(TnaProgress? progress, bool isLaptop) =>
    progress == null
    ? Text(
        '-',
        style: AppTextStyles.tableData.copyWith(fontSize: isLaptop ? 11 : 12),
      )
    : _TnaProgressCell(
        percentage: progress.percentage,
        progressColor:
            progress.status?.progressColor ?? AppColors.textSecondary,
      );

class _TnaProgressCell extends StatelessWidget {
  final int percentage;
  final Color progressColor;

  const _TnaProgressCell({
    super.key,
    required this.percentage,
    required this.progressColor,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);

    final double barWidth = isLaptop ? 50 : 74;
    final double barHeight = isLaptop ? 5 : 6;
    final double triangleSize = isLaptop ? 6 : 6;

    // Keep 2% wide enough to show the rounded left edge.
    const double minimumProgressWidth = 8;

    final double progressWidth = percentage <= 2
        ? minimumProgressWidth
        : barWidth * (percentage.clamp(0, 100) / 100);

    final double triangleLeft = (progressWidth - triangleSize / 2).clamp(
      0.0,
      barWidth - triangleSize,
    );

    return SizedBox(
      width: 74,
      height: 26,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 4,
            child: Container(
              width: barWidth,
              height: barHeight,
              decoration: BoxDecoration(
                color: const Color(0xFFBDBDBD),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 4,
            child: Container(
              width: progressWidth,
              height: barHeight,
              decoration: BoxDecoration(
                color: progressColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Positioned(
            left: triangleLeft,
            top: isLaptop ? 8 : 10,
            child: CustomPaint(
              size: Size(triangleSize, triangleSize),
              painter: _TnaProgressTrianglePainter(),
            ),
          ),
          Positioned(
            left: 0,
            top: 14,
            width: barWidth,
            child: Align(
              // Follows the marker; flush left at low %, flush right at high %.
              alignment: Alignment((progressWidth / barWidth) * 2 - 1, 0),
              child: Text(
                '$percentage%',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  color: Color(0xFF3E3E3E),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The TNA page's progress bar (bar, marker triangle, percentage), for other
/// tables.
class TnaProgressBar extends _TnaProgressCell {
  const TnaProgressBar({
    super.key,
    required super.percentage,
    required super.progressColor,
  }) : super();
}

class _TnaProgressTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF3E3E3E)
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}

// ═══════════════════════════════════════════════════════════════════
// COST SHEET TABLE (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _CostSheetColumnSpec {
  final String label;
  final double width;
  final bool hasFilter;
  final String? filterKey;
  final String Function(CostSheetRow row)? valueOf;

  const _CostSheetColumnSpec(
    this.label,
    this.width, {
    this.hasFilter = true,
    this.filterKey,
    this.valueOf,
  });
}

String _costSheetValueCsNumber(CostSheetRow r) => r.csNumber;
String _costSheetValueBuyer(CostSheetRow r) => r.buyer;
String _costSheetValueStyle(CostSheetRow r) => r.style;
String _costSheetValueOrderQty(CostSheetRow r) => r.orderQty;
String _costSheetValueCm(CostSheetRow r) => r.cm;
String _costSheetValueFob(CostSheetRow r) => r.fob;
String _costSheetValueMcEarning(CostSheetRow r) => r.mcEarning;
String _costSheetValueCreateDate(CostSheetRow r) => r.createDate;
String _costSheetValueShipDate(CostSheetRow r) => r.shipDate;
String _costSheetValueApproveDate(CostSheetRow r) => r.approveDate;
String _costSheetValueOrderLeadTime(CostSheetRow r) => r.orderLeadTime;
String _costSheetValueStatus(CostSheetRow r) => r.statusLabel;

const List<_CostSheetColumnSpec> _costSheetColumns = [
  _CostSheetColumnSpec('SL', 40, hasFilter: false),
  _CostSheetColumnSpec(
    'CS Number',
    100,
    filterKey: 'orderNo',
    valueOf: _costSheetValueCsNumber,
  ),
  _CostSheetColumnSpec(
    'Buyer',
    160,
    filterKey: 'buyer',
    valueOf: _costSheetValueBuyer,
  ),
  _CostSheetColumnSpec(
    'Style',
    170,
    filterKey: 'style',
    valueOf: _costSheetValueStyle,
  ),
  _CostSheetColumnSpec(
    'Order Qty',
    100,
    filterKey: 'qty',
    valueOf: _costSheetValueOrderQty,
  ),
  _CostSheetColumnSpec('CM', 70, filterKey: 'cm', valueOf: _costSheetValueCm),
  _CostSheetColumnSpec(
    'FOB',
    70,
    filterKey: 'fob',
    valueOf: _costSheetValueFob,
  ),
  _CostSheetColumnSpec(
    'MC earning',
    95,
    filterKey: 'mcEarningPerDay',
    valueOf: _costSheetValueMcEarning,
  ),
  _CostSheetColumnSpec(
    'Create Date',
    110,
    filterKey: 'createdAt',
    valueOf: _costSheetValueCreateDate,
  ),
  _CostSheetColumnSpec(
    'Ship date',
    110,
    filterKey: 'shipment',
    valueOf: _costSheetValueShipDate,
  ),
  _CostSheetColumnSpec(
    'Approve date',
    110,
    filterKey: 'approvedDate',
    valueOf: _costSheetValueApproveDate,
  ),
  _CostSheetColumnSpec(
    'Order Lead Time',
    100,
    valueOf: _costSheetValueOrderLeadTime,
  ),
  _CostSheetColumnSpec(
    'Status',
    190,
    filterKey: 'status',
    valueOf: _costSheetValueStatus,
  ),
];

List<_CostSheetColumnSpec> _getCostSheetColumns(BuildContext context) {
  if (Responsive.isLaptop(context)) {
    return [
      _CostSheetColumnSpec('#', 24, hasFilter: false),
      _CostSheetColumnSpec(
        'CS Number',
        65,
        filterKey: 'orderNo',
        valueOf: _costSheetValueCsNumber,
      ),
      _CostSheetColumnSpec(
        'Buyer',
        75,
        filterKey: 'buyer',
        valueOf: _costSheetValueBuyer,
      ),
      _CostSheetColumnSpec(
        'Style',
        90,
        filterKey: 'style',
        valueOf: _costSheetValueStyle,
      ),
      _CostSheetColumnSpec(
        'Order Qty',
        60,
        filterKey: 'qty',
        valueOf: _costSheetValueOrderQty,
      ),
      _CostSheetColumnSpec(
        'CM',
        45,
        filterKey: 'cm',
        valueOf: _costSheetValueCm,
      ),
      _CostSheetColumnSpec(
        'FOB',
        45,
        filterKey: 'fob',
        valueOf: _costSheetValueFob,
      ),
      _CostSheetColumnSpec(
        'MC earning',
        65,
        filterKey: 'mcEarningPerDay',
        valueOf: _costSheetValueMcEarning,
      ),
      _CostSheetColumnSpec(
        'Create Date',
        70,
        filterKey: 'createdAt',
        valueOf: _costSheetValueCreateDate,
      ),
      _CostSheetColumnSpec(
        'Ship date',
        70,
        filterKey: 'shipment',
        valueOf: _costSheetValueShipDate,
      ),
      _CostSheetColumnSpec(
        'Approve date',
        70,
        filterKey: 'approvedDate',
        valueOf: _costSheetValueApproveDate,
      ),
      _CostSheetColumnSpec(
        'Order Lead Time',
        70,
        valueOf: _costSheetValueOrderLeadTime,
      ),
      _CostSheetColumnSpec(
        'Status',
        130,
        filterKey: 'status',
        valueOf: _costSheetValueStatus,
      ),
    ];
  }

  return _costSheetColumns;
}

List<String> _costSheetDistinctValues(
  _CostSheetColumnSpec column,
  List<CostSheetRow> rows,
) {
  final valueOf = column.valueOf;
  if (valueOf == null) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final row in rows) {
    if (seen.add(valueOf(row))) result.add(valueOf(row));
  }
  return result;
}

TextStyle get _costSheetRowTextStyle => AppTextStyles.tableData.copyWith(
  letterSpacing: .2,
  fontSize: 14,
  fontWeight: FontWeight.w500,
  color: const Color(0xFF3E3E3E),
  height: 1.2,
);

class CostSheetTableWidget extends StatefulWidget {
  final String pageKey;
  final List<CostSheetRow> rows;
  final ServerListSource<CostSheetRow>? server;
  final String serverSearch;
  final Map<String, String> serverParams;
  final int serverPageSize;
  final int serverReloadToken;
  final String? exportName;
  final String? serverEmptyMessage;
  final VoidCallback? onClearAllServerFilters;

  /// Every row of the list when [rows] is one page of it: column filters,
  /// sort and filter values then cover the whole list (see [pager]).
  final List<CostSheetRow>? allRows;

  /// Rows on earlier pages, so SL continues across pages.
  final int serialStart;
  final void Function(CostSheetRow row)? onRowTap;

  /// The page's own paging: the table draws the pager, and pages a
  /// column-filtered or sorted result itself (SL from 01) — as
  /// [UniversalTableWidget.pager].
  final TablePager? pager;

  const CostSheetTableWidget({
    super.key,
    required this.pageKey,
    required this.rows,
    this.allRows,
    this.onRowTap,
    this.serialStart = 0,
    this.pager,
    this.server,
    this.serverSearch = '',
    this.serverParams = const {},
    this.serverPageSize = 10,
    this.serverReloadToken = 0,
    this.exportName,
    this.serverEmptyMessage,
    this.onClearAllServerFilters,
  });

  @override
  State<CostSheetTableWidget> createState() => _CostSheetTableWidgetState();
}

class _CostSheetTableWidgetState extends State<CostSheetTableWidget> {
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumnIndex;
  bool _sortAscending = true;
  final ScrollController _horizontalScrollController = ScrollController();

  /// The page of a filtered or sorted result the table pages itself.
  int _ownPage = 1;

  bool get _columnOperation =>
      _activeFilters.isNotEmpty || _sortColumnIndex != null;

  /// The whole list when the page handed it over, else [rows].
  List<CostSheetRow> get _allRows => widget.allRows ?? widget.rows;
  ServerListController<CostSheetRow>? _server;

  double _totalWidth(List<_CostSheetColumnSpec> columns) =>
      columns.fold(0, (sum, c) => sum + c.width);

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(widget.pageKey));
    final sort = TableFilterStore.getSort(widget.pageKey);
    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
    TableFilterStore.addResetListener(widget.pageKey, _onStoreReset);
    _createServer();
  }

  void _createServer() {
    final source = widget.server;
    if (source == null) return;
    _server = ServerListController<CostSheetRow>(
      pageKey: widget.pageKey,
      source: source,
      pageSize: widget.serverPageSize,
      search: widget.serverSearch,
      params: widget.serverParams,
    )..addListener(_onServerChanged);
    _server!.refresh();
  }

  void _onServerChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(covariant CostSheetTableWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.server != oldWidget.server) {
      _server?.removeListener(_onServerChanged);
      _server?.dispose();
      _server = null;
      _createServer();
      return;
    }
    final server = _server;
    if (server == null) return;
    server.source = widget.server!;
    if (widget.serverSearch != oldWidget.serverSearch) {
      server.setSearch(widget.serverSearch);
    }
    if (!mapEquals(widget.serverParams, oldWidget.serverParams)) {
      server.setParams(widget.serverParams);
    }
    if (widget.serverReloadToken != oldWidget.serverReloadToken) {
      server.refresh();
    }
  }

  @override
  void dispose() {
    TableFilterStore.removeResetListener(widget.pageKey, _onStoreReset);
    _horizontalScrollController.dispose();
    _server?.removeListener(_onServerChanged);
    _server?.dispose();
    super.dispose();
  }

  /// A page's "Clear filters" (TableFilterStore.clearTable) or a menu
  /// change reset this table: no column filter, no sort.
  void _onStoreReset() {
    if (!mounted) return;
    setState(() {
      _activeFilters = {};
      _sortColumnIndex = null;
      _sortAscending = true;
      _ownPage = 1;
    });
  }

  /// The chip bar's "Clear all": every column filter and the sort.
  void _clearAll() => TableFilterStore.clearTable(widget.pageKey);

  /// A chip's ✕: that column's filter only.
  void _removeFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  /// A column's filter values: only what the other column filters leave
  /// (cascading), over the whole list.
  List<String> _valuesFor(int column) => cascadingValues<CostSheetRow>(
    rows: _allRows,
    activeFilters: _activeFilters,
    valueOf: (row, c) => _costSheetColumns[c].valueOf?.call(row) ?? '',
    column: column,
  );

  List<CostSheetRow> get _visibleRows {
    // A filter or sort covers the whole list, not just this page.
    final source = _columnOperation ? _allRows : widget.rows;
    var result = source.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _costSheetColumns[entry.key].valueOf!;
        if (!entry.value.contains(valueOf(row))) return false;
      }
      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;

    if (sortIndex != null) {
      final valueOf = _costSheetColumns[sortIndex].valueOf!;

      result.sort((a, b) {
        final cmp = compareTableValues(valueOf(a), valueOf(b));

        return _sortAscending ? cmp : -cmp;
      });
    }

    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _ownPage = 1;
    });
    TableFilterStore.setSort(widget.pageKey, columnIndex, ascending);
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _valuesFor(columnIndex);

    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);

      if (_sortColumnIndex == columnIndex) {
        _sortColumnIndex = null;
      }
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(widget.pageKey, null, _sortAscending);
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = _server;
    if (server != null) return _buildServerTable(context, server);
    return _buildLocalTable(context);
  }

  Widget _buildServerTable(
    BuildContext context,
    ServerListController<CostSheetRow> server,
  ) {
    final columns = _getCostSheetColumns(context);
    final page = server.page;
    if (page == null) {
      if (server.error != null) {
        return Padding(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Failed to load cost sheets'),
              const SizedBox(height: 8),
              Text('${server.error}', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              TextButton(onPressed: server.refresh, child: const Text('Retry')),
            ],
          ),
        );
      }
      return const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = _totalWidth(columns);
        final fitsFlex = constraints.maxWidth >= tableWidth;
        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CostSheetHeaderRow(
              columns: columns,
              fitsFlex: fitsFlex,
              allRows: const [],
              activeFilters: const {},
              sortColumnIndex: null,
              onSort: (_, _) {},
              onFilterApply: (_, _) {},
              onClear: (_) {},
              server: server,
            ),
            if (page.items.isEmpty)
              server.hasColumnFilters || server.query.search.isNotEmpty
                  ? TableEmptyFilterMessage(
                      onClearAll: () => _clearServerFilters(server),
                    )
                  : _ServerMessageRow(
                      text: widget.serverEmptyMessage ?? 'No cost sheets found',
                    ),
            for (var i = 0; i < page.items.length; i++)
              _CostSheetDataRow(
                columns: columns,
                rowNumber: page.serialStart + i + 1,
                row: page.items[i],
                fitsFlex: fitsFlex,
                onTap: widget.onRowTap == null
                    ? null
                    : () => widget.onRowTap!(page.items[i]),
              ),
          ],
        );

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: fitsFlex
              ? table
              : Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: tableWidth, child: table),
                  ),
                ),
        );
      },
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (server.error != null)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              'Could not refresh cost sheets: ${server.error}',
              style: const TextStyle(color: Colors.red),
            ),
          ),
        _serverToolbar(server, columns),
        grid,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  page.showingLabel,
                  style: AppTextStyles.tableData.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
              if (page.pageCount > 1)
                PaginationWidget(
                  currentPage: page.page,
                  totalPages: page.pageCount,
                  onPageChanged: server.setPage,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _serverToolbar(
    ServerListController<CostSheetRow> server,
    List<_CostSheetColumnSpec> columns,
  ) {
    final labels = {
      for (final column in columns)
        if (column.filterKey != null) column.filterKey!: column.label,
    };
    final chips = [
      for (final filter in server.filters.values)
        InputChip(
          label: Text(
            describeListFilter(labels[filter.column] ?? filter.column, filter),
          ),
          onDeleted: () => server.setFilter(filter.column, null),
        ),
    ];
    final exportColumns = [
      for (final column in columns)
        if (column.filterKey != null) column.filterKey!,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ...chips,
          if (chips.isNotEmpty)
            TextButton(
              onPressed: () => _clearServerFilters(server),
              child: const Text('Clear all'),
            ),
          if (widget.exportName != null)
            TextButton.icon(
              onPressed: () =>
                  server.exportExcel(widget.exportName!, exportColumns),
              icon: const Icon(Icons.download_outlined, size: 18),
              label: const Text('Export to Excel'),
            ),
          if (server.loading)
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
    );
  }

  void _clearServerFilters(ServerListController<CostSheetRow> server) {
    server.clearColumnFilters();
    widget.onClearAllServerFilters?.call();
  }

  Widget _buildLocalTable(BuildContext context) {
    final slice = tablePageSlice(
      matched: _visibleRows,
      columnOperation: _columnOperation,
      filtered: _activeFilters.isNotEmpty,
      unfilteredCount: _allRows.length,
      usesAllRows: widget.allRows != null,
      pager: widget.pager,
      ownPage: _ownPage,
      onOwnPageChanged: (page) => setState(() => _ownPage = page),
      serialStart: widget.serialStart,
      summaryStyle: AppTextStyles.tableData.copyWith(
        color: AppColors.textSecondary,
      ),
    );
    final rows = slice.rows;
    final columns = _getCostSheetColumns(context);

    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final tableWidth = _totalWidth(columns);
        final fitsFlex = constraints.maxWidth >= tableWidth;

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _CostSheetHeaderRow(
              columns: columns,
              fitsFlex: fitsFlex,
              allRows: _allRows,
              valuesFor: _valuesFor,
              activeFilters: _activeFilters,
              sortColumnIndex: _sortColumnIndex,
              onSort: _applySort,
              onFilterApply: _applyFilter,
              onClear: _clearColumn,
            ),
            // The column filters left nothing: the header stays, with why.
            if (rows.isEmpty && _activeFilters.isNotEmpty)
              TableEmptyFilterMessage(onClearAll: _clearAll),
            for (var i = 0; i < rows.length; i++)
              _CostSheetDataRow(
                columns: columns,
                rowNumber: slice.firstSerial + i,
                row: rows[i],
                fitsFlex: fitsFlex,
                onTap: widget.onRowTap == null
                    ? null
                    : () => widget.onRowTap!(rows[i]),
              ),
          ],
        );

        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: fitsFlex
              ? table
              : Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: tableWidth, child: table),
                  ),
                ),
        );
      },
    );
    final chips = TableFilterChips.orNull(
      columnLabels: [for (final c in _costSheetColumns) c.label],
      activeFilters: _activeFilters,
      onRemove: _removeFilter,
      onClearAll: _clearAll,
    );
    final footer = slice.footer;
    if (chips == null && footer == null) return grid;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?chips, grid, ?footer],
    );
  }
}

Widget _costSheetColumnSlot(
  _CostSheetColumnSpec column,
  bool fitsFlex,
  Widget child, {
  bool showLeftBorder = true,
}) {
  final bordered = Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: showLeftBorder
        ? const BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.border)),
          )
        : null,
    child: child,
  );

  return fitsFlex
      ? Expanded(flex: column.width.round(), child: bordered)
      : SizedBox(width: column.width, child: bordered);
}

class _CostSheetHeaderRow extends StatelessWidget {
  final List<_CostSheetColumnSpec> columns;
  final bool fitsFlex;
  final List<CostSheetRow> allRows;

  /// A column's filter values (cascading: only what the other filters
  /// leave); [allRows]' values when null.
  final List<String> Function(int column)? valuesFor;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;
  final void Function(int columnIndex, bool ascending) onSort;
  final void Function(int columnIndex, Set<String> values) onFilterApply;
  final void Function(int columnIndex) onClear;
  final ServerListController<CostSheetRow>? server;

  const _CostSheetHeaderRow({
    required this.columns,
    required this.fitsFlex,
    required this.allRows,
    this.valuesFor,
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
    this.server,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);
    const headerColor = Color(0xFF3E3E3E);

    return Container(
      height: isLaptop ? 40 : 48,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(8),
          topRight: Radius.circular(8),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns.length; i++)
            _costSheetColumnSlot(
              columns[i],
              fitsFlex,
              Padding(
                padding: EdgeInsets.symmetric(horizontal: isLaptop ? 4 : 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        columns[i].label,
                        style: AppTextStyles.tableHeader.copyWith(
                          fontSize: isLaptop ? 11 : 14,
                          fontWeight: isLaptop
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: headerColor,
                        ),
                        // SL (no filter) is centred over its centred cells;
                        // every other header is left-aligned like its cells.
                        textAlign: columns[i].hasFilter
                            ? TextAlign.start
                            : TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (server != null && columns[i].filterKey != null)
                      ServerColumnFilterButton(
                        key: ValueKey(
                          'cost-sheet-server-filter-${columns[i].filterKey}',
                        ),
                        column: columns[i].filterKey!,
                        filter: server!.filters[columns[i].filterKey],
                        sorted: server!.query.sort == columns[i].filterKey,
                        loadValues: (valueSearch) => server!.fetchValues(
                          columns[i].filterKey!,
                          valueSearch: valueSearch,
                        ),
                        onSort: (ascending) => server!.setSort(
                          columns[i].filterKey!,
                          ascending: ascending,
                        ),
                        onApply: (filter) =>
                            server!.setFilter(columns[i].filterKey!, filter),
                        onClear: () =>
                            server!.clearColumn(columns[i].filterKey!),
                      )
                    else if (server == null && columns[i].hasFilter)
                      ColumnFilterButton(
                        values:
                            valuesFor?.call(i) ??
                            _costSheetDistinctValues(columns[i], allRows),
                        selected: activeFilters[i],
                        iconColor: headerColor,
                        active:
                            activeFilters.containsKey(i) ||
                            sortColumnIndex == i,
                        onSort: (ascending) => onSort(i, ascending),
                        onApply: (values) => onFilterApply(i, values),
                        onClear: () => onClear(i),
                      ),
                  ],
                ),
              ),
              showLeftBorder: i > 0,
            ),
        ],
      ),
    );
  }
}

class _CostSheetDataRow extends StatelessWidget {
  final List<_CostSheetColumnSpec> columns;
  final int rowNumber;
  final CostSheetRow row;
  final bool fitsFlex;
  final VoidCallback? onTap;

  const _CostSheetDataRow({
    required this.columns,
    required this.rowNumber,
    required this.row,
    required this.fitsFlex,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop = Responsive.isLaptop(context);
    final textStyle = _costSheetRowTextStyle.copyWith(
      fontSize: isLaptop ? 11 : 14,
      fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
    );
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _cell(
                context,
                columns[0],
                _sel('$rowNumber', textStyle),
                alignment: Alignment.center,
              ),
              _cell(
                context,
                columns[1],
                _opens(_csNumberText(row.csNumber, textStyle)),
              ),
              _cell(context, columns[2], _sel(row.buyer, textStyle)),
              _cell(
                context,
                columns[3],
                _CostSheetStyleCell(
                  style: row.style,
                  imageUrl: row.styleImage,
                  isLaptop: isLaptop,
                ),
              ),
              _cell(context, columns[4], _sel(row.orderQty, textStyle)),
              _cell(context, columns[5], _sel(row.cm, textStyle)),
              _cell(context, columns[6], _sel(row.fob, textStyle)),
              _cell(context, columns[7], _sel(row.mcEarning, textStyle)),
              _cell(context, columns[8], _sel(row.createDate, textStyle)),
              _cell(context, columns[9], _sel(row.shipDate, textStyle)),
              _cell(context, columns[10], _sel(row.approveDate, textStyle)),
              _cell(context, columns[11], _sel(row.orderLeadTime, textStyle)),
              _cell(
                context,
                columns[12],
                Tooltip(
                  message: row.revisionStatusDetails.isEmpty
                      ? row.statusLabel
                      : '${row.statusLabel}\n${row.revisionStatusDetails}',
                  child: CostSheetStatusPill(
                    status: row.status,
                    label: row.statusLabel,
                    wrap: true,
                    isLaptop: isLaptop,
                    flat: true,
                  ),
                ),
                alignment: Alignment.centerLeft,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Plain wrapping Text (the original look) inside its own selection area.
  Widget _sel(String value, TextStyle style) => Text(value, style: style);

  // Only the CS Number opens the details; the other cells are selectable.
  // Text sets its own I-beam cursor inside a selection area; the selection
  // style's mouseCursor is what overrides it.
  Widget _csNumberText(String value, TextStyle style) =>
      DefaultSelectionStyle.merge(
        mouseCursor: onTap == null ? null : SystemMouseCursors.click,
        child: Text(value, style: style),
      );

  // A raw pointer listener (not the gesture arena) so a plain click still
  // opens the details while a drag selects the text.
  Widget _opens(Widget child) {
    Offset? downAt;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => downAt = e.position,
      onPointerUp: (e) {
        final start = downAt;
        downAt = null;
        if (start != null && (e.position - start).distance < 4) onTap?.call();
      },
      child: child,
    );
  }

  Widget _cell(
    BuildContext context,
    _CostSheetColumnSpec col,
    Widget child, {
    AlignmentGeometry alignment = Alignment.centerLeft,
  }) {
    final columnIndex = columns.indexOf(col);
    final isLaptop = Responsive.isLaptop(context);

    return _costSheetColumnSlot(
      col,
      fitsFlex,
      Padding(
        padding: EdgeInsets.symmetric(
          horizontal: isLaptop ? 6 : 11.5,
          vertical: 4,
        ),
        child: Align(alignment: alignment, child: child),
      ),
      showLeftBorder: columnIndex > 0,
    );
  }
}

class _CostSheetStyleCell extends StatelessWidget {
  final String style;
  final String imageUrl;
  final bool isLaptop;

  const _CostSheetStyleCell({
    required this.style,
    this.imageUrl = '',
    this.isLaptop = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconBoxSize = isLaptop ? 24.0 : 32.0;
    final iconSize = isLaptop ? 14.0 : 18.0;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: iconBoxSize,
          height: iconBoxSize,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.tableHeaderBg,
            borderRadius: BorderRadius.circular(4),
          ),
          child: imageUrl.isEmpty
              ? Icon(
                  Icons.checkroom,
                  size: iconSize,
                  color: AppColors.textSecondary,
                )
              : Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Icon(
                    Icons.checkroom,
                    size: iconSize,
                    color: AppColors.textSecondary,
                  ),
                ),
        ),
        SizedBox(width: isLaptop ? 6 : 8),
        Flexible(
          child: Text(
            style,
            style: _costSheetRowTextStyle.copyWith(
              fontSize: isLaptop ? 11 : 14,
              fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class CostSheetStatusPill extends StatelessWidget {
  final CostSheetStatus status;
  final String? label;
  final bool wrap;
  final bool isLaptop;

  /// Flat 4px-rounded pill with no outline (the cost sheet list design).
  final bool flat;

  const CostSheetStatusPill({
    super.key,
    required this.status,
    this.label,
    this.wrap = false,
    this.isLaptop = false,
    this.flat = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isLaptop ? 8 : 10,
        vertical: isLaptop ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: status.bgColor,
        borderRadius: BorderRadius.circular(flat ? 4 : 999),
        border: flat ? null : Border.all(color: status.textColor, width: 1),
      ),
      child: Text(
        label ?? status.label,
        softWrap: wrap,
        maxLines: wrap ? 3 : 1,
        overflow: wrap ? TextOverflow.ellipsis : null,
        textAlign: wrap ? TextAlign.center : null,
        style: AppTextStyles.badgeText.copyWith(
          color: status.textColor,
          fontSize: isLaptop ? 10 : (flat ? 11 : null),
          fontWeight: isLaptop ? FontWeight.w600 : null,
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// PRICE QUOTATION TABLE (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _PriceQuotationColumn {
  final String label;
  final double width;
  final String Function(PriceQuotationRow row)? valueOf;

  const _PriceQuotationColumn(this.label, this.width, {this.valueOf});
}

String _priceQuotationCsNumber(PriceQuotationRow row) => row.csNumber;
String _priceQuotationBuyer(PriceQuotationRow row) => row.buyer;
String _priceQuotationStyle(PriceQuotationRow row) => row.style;
String _priceQuotationUsnNumber(PriceQuotationRow row) => row.resolvedUsnNumber;
String _priceQuotationItemName(PriceQuotationRow row) => row.itemName;
String _priceQuotationItemDescription(PriceQuotationRow row) =>
    row.itemDescription;
String _priceQuotationSource(PriceQuotationRow row) => row.source;
String _priceQuotationCostPrice(PriceQuotationRow row) => row.costPrice;
String _priceQuotationApprovedPrice(PriceQuotationRow row) => row.approvedPrice;
String _priceQuotationStatus(PriceQuotationRow row) => row.status.label;

const List<_PriceQuotationColumn> _priceQuotationTableColumns = [
  _PriceQuotationColumn('SL', 36),
  _PriceQuotationColumn('CS Number', 80, valueOf: _priceQuotationCsNumber),
  _PriceQuotationColumn('Buyer', 95, valueOf: _priceQuotationBuyer),
  _PriceQuotationColumn('Style', 65, valueOf: _priceQuotationStyle),
  _PriceQuotationColumn('USN Number', 95, valueOf: _priceQuotationUsnNumber),
  _PriceQuotationColumn('Item Name', 120, valueOf: _priceQuotationItemName),
  _PriceQuotationColumn(
    'Item Description',
    145,
    valueOf: _priceQuotationItemDescription,
  ),
  _PriceQuotationColumn('Source', 95, valueOf: _priceQuotationSource),
  _PriceQuotationColumn('Cost Price', 75, valueOf: _priceQuotationCostPrice),
  _PriceQuotationColumn(
    'Approved\nPrice',
    75,
    valueOf: _priceQuotationApprovedPrice,
  ),
  _PriceQuotationColumn('Status', 120, valueOf: _priceQuotationStatus),
];

List<String> _priceQuotationDistinctValues(
  _PriceQuotationColumn column,
  List<PriceQuotationRow> rows,
) {
  final valueOf = column.valueOf;
  if (valueOf == null) return const [];
  final seen = <String>{};
  return [
    for (final row in rows)
      if (seen.add(valueOf(row))) valueOf(row),
  ];
}

class PriceQuotationTableWidget extends StatefulWidget {
  final String pageKey;
  final List<PriceQuotationRow> rows;

  /// Every row of the list when [rows] is one page of it: column filters,
  /// sort and filter values then cover the whole list (see [pager]).
  final List<PriceQuotationRow>? allRows;
  final int startingRowNumber;
  final void Function(PriceQuotationRow row)? onRowTap;

  /// Called when an approved row's Item Name is clicked (same look, hand
  /// cursor); null leaves the Item Name as it was.
  final void Function(PriceQuotationRow row)? onItemTap;

  /// Called when a row's CS Number is clicked (same look, hand cursor); null
  /// leaves the CS Number as it was.
  final void Function(PriceQuotationRow row)? onCsTap;

  /// The page's own paging: the table draws the pager, and pages a
  /// column-filtered or sorted result itself (SL from 01) — as
  /// [UniversalTableWidget.pager].
  final TablePager? pager;

  const PriceQuotationTableWidget({
    super.key,
    required this.pageKey,
    required this.rows,
    this.allRows,
    this.startingRowNumber = 1,
    this.onRowTap,
    this.onItemTap,
    this.onCsTap,
    this.pager,
  });

  @override
  State<PriceQuotationTableWidget> createState() => _PriceQuotationTableState();
}

class _PriceQuotationTableState extends State<PriceQuotationTableWidget> {
  late Map<int, Set<String>> _activeFilters;
  int? _sortColumnIndex;
  bool _sortAscending = true;
  final ScrollController _horizontalScrollController = ScrollController();

  /// The page of a filtered or sorted result the table pages itself.
  int _ownPage = 1;

  bool get _columnOperation =>
      _activeFilters.isNotEmpty || _sortColumnIndex != null;

  /// The whole list when the page handed it over, else [rows].
  List<PriceQuotationRow> get _allRows => widget.allRows ?? widget.rows;

  double get _totalWidth =>
      _priceQuotationTableColumns.fold(0, (sum, column) => sum + column.width);

  @override
  void initState() {
    super.initState();
    _activeFilters = Map.of(TableFilterStore.getFilters(widget.pageKey));
    final sort = TableFilterStore.getSort(widget.pageKey);
    _sortColumnIndex = sort.columnIndex;
    _sortAscending = sort.ascending;
    TableFilterStore.addResetListener(widget.pageKey, _onStoreReset);
  }

  @override
  void dispose() {
    TableFilterStore.removeResetListener(widget.pageKey, _onStoreReset);
    _horizontalScrollController.dispose();
    super.dispose();
  }

  /// A page's "Clear filters" (TableFilterStore.clearTable) or a menu
  /// change reset this table: no column filter, no sort.
  void _onStoreReset() {
    if (!mounted) return;
    setState(() {
      _activeFilters = {};
      _sortColumnIndex = null;
      _sortAscending = true;
      _ownPage = 1;
    });
  }

  /// The chip bar's "Clear all": every column filter and the sort.
  void _clearAll() => TableFilterStore.clearTable(widget.pageKey);

  /// A chip's ✕: that column's filter only.
  void _removeFilter(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  /// A column's filter values: only what the other column filters leave
  /// (cascading), over the whole list.
  List<String> _valuesFor(int column) => cascadingValues<PriceQuotationRow>(
    rows: _allRows,
    activeFilters: _activeFilters,
    valueOf: (row, c) =>
        _priceQuotationTableColumns[c].valueOf?.call(row) ?? '',
    column: column,
  );

  List<PriceQuotationRow> get _visibleRows {
    // A filter or sort covers the whole list, not just this page.
    final source = _columnOperation ? _allRows : widget.rows;
    final result = source.where((row) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _priceQuotationTableColumns[entry.key].valueOf!;
        if (!entry.value.contains(valueOf(row))) return false;
      }
      return true;
    }).toList();
    final sortIndex = _sortColumnIndex;
    if (sortIndex != null) {
      final valueOf = _priceQuotationTableColumns[sortIndex].valueOf!;
      result.sort((a, b) {
        final comparison = compareTableValues(valueOf(a), valueOf(b));
        return _sortAscending ? comparison : -comparison;
      });
    }
    return result;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _ownPage = 1;
    });
    TableFilterStore.setSort(widget.pageKey, columnIndex, ascending);
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _valuesFor(columnIndex);
    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      if (_sortColumnIndex == columnIndex) _sortColumnIndex = null;
      _ownPage = 1;
    });
    TableFilterStore.setFilters(widget.pageKey, _activeFilters);
    if (_sortColumnIndex == null) {
      TableFilterStore.setSort(widget.pageKey, null, _sortAscending);
    }
  }

  @override
  Widget build(BuildContext context) {
    final slice = tablePageSlice(
      matched: _visibleRows,
      columnOperation: _columnOperation,
      filtered: _activeFilters.isNotEmpty,
      unfilteredCount: _allRows.length,
      usesAllRows: widget.allRows != null,
      pager: widget.pager,
      ownPage: _ownPage,
      onOwnPageChanged: (page) => setState(() => _ownPage = page),
      serialStart: widget.startingRowNumber - 1,
      summaryStyle: AppTextStyles.tableData.copyWith(
        color: AppColors.textSecondary,
      ),
    );
    final rows = slice.rows;
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        final fits = constraints.maxWidth >= _totalWidth;
        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PriceQuotationHeader(
              fits: fits,
              allRows: _allRows,
              valuesFor: _valuesFor,
              activeFilters: _activeFilters,
              sortColumnIndex: _sortColumnIndex,
              onSort: _applySort,
              onFilterApply: _applyFilter,
              onClear: _clearColumn,
            ),
            // The column filters left nothing: the header stays, with why.
            if (rows.isEmpty && _activeFilters.isNotEmpty)
              TableEmptyFilterMessage(onClearAll: _clearAll),
            for (var index = 0; index < rows.length; index++)
              _PriceQuotationDataRow(
                rowNumber: slice.firstSerial + index,
                row: rows[index],
                fits: fits,
                onTap: widget.onRowTap == null
                    ? null
                    : () => widget.onRowTap!(rows[index]),
                onItemTap: widget.onItemTap == null
                    ? null
                    : () => widget.onItemTap!(rows[index]),
                onCsTap: widget.onCsTap == null
                    ? null
                    : () => widget.onCsTap!(rows[index]),
              ),
          ],
        );
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(
              left: BorderSide(color: AppColors.border),
              top: BorderSide(color: AppColors.border),
              right: BorderSide(color: AppColors.border),
              bottom: BorderSide(color: AppColors.border),
            ),
          ),
          child: fits
              ? table
              : Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: _totalWidth, child: table),
                  ),
                ),
        );
      },
    );
    final chips = TableFilterChips.orNull(
      columnLabels: [for (final c in _priceQuotationTableColumns) c.label],
      activeFilters: _activeFilters,
      onRemove: _removeFilter,
      onClearAll: _clearAll,
    );
    final footer = slice.footer;
    if (chips == null && footer == null) return grid;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [?chips, grid, ?footer],
    );
  }
}

Widget _priceQuotationColumnSlot(
  _PriceQuotationColumn column,
  bool fits,
  Widget child, {
  bool showLeftBorder = true,
}) {
  final bordered = Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: showLeftBorder
        ? const BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.border)),
          )
        : null,
    child: child,
  );
  return fits
      ? Expanded(flex: column.width.round(), child: bordered)
      : SizedBox(width: column.width, child: bordered);
}

class _PriceQuotationHeader extends StatelessWidget {
  final bool fits;
  final List<PriceQuotationRow> allRows;

  /// A column's filter values (cascading: only what the other filters
  /// leave); [allRows]' values when null.
  final List<String> Function(int column)? valuesFor;
  final Map<int, Set<String>> activeFilters;
  final int? sortColumnIndex;
  final void Function(int, bool) onSort;
  final void Function(int, Set<String>) onFilterApply;
  final void Function(int) onClear;

  const _PriceQuotationHeader({
    required this.fits,
    required this.allRows,
    this.valuesFor,
    required this.activeFilters,
    required this.sortColumnIndex,
    required this.onSort,
    required this.onFilterApply,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    decoration: const BoxDecoration(
      color: AppColors.tableHeaderBg,
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < _priceQuotationTableColumns.length; index++)
          _priceQuotationColumnSlot(
            _priceQuotationTableColumns[index],
            fits,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _priceQuotationTableColumns[index].label,
                      style: AppTextStyles.tableHeader,
                      textAlign: index == 0
                          ? TextAlign.center
                          : TextAlign.start,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_priceQuotationTableColumns[index].valueOf != null)
                    ColumnFilterButton(
                      values:
                          valuesFor?.call(index) ??
                          _priceQuotationDistinctValues(
                            _priceQuotationTableColumns[index],
                            allRows,
                          ),
                      selected: activeFilters[index],
                      active:
                          activeFilters.containsKey(index) ||
                          sortColumnIndex == index,
                      onSort: (ascending) => onSort(index, ascending),
                      onApply: (values) => onFilterApply(index, values),
                      onClear: () => onClear(index),
                    ),
                ],
              ),
            ),
            showLeftBorder: index > 0,
          ),
      ],
    ),
  );
}

class _PriceQuotationDataRow extends StatelessWidget {
  final int rowNumber;
  final PriceQuotationRow row;
  final bool fits;
  final VoidCallback? onTap;

  /// Set: clicking an approved row's Item Name calls it.
  final VoidCallback? onItemTap;

  /// Set: clicking the row's CS Number calls it.
  final VoidCallback? onCsTap;

  const _PriceQuotationDataRow({
    required this.rowNumber,
    required this.row,
    required this.fits,
    this.onTap,
    this.onItemTap,
    this.onCsTap,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: InkWell(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Only this cell is centered
            _cell(
              0,
              Text('$rowNumber', style: AppTextStyles.tableData),
              alignment: Alignment.center,
            ),
            // All other cells use the default (left)
            _cell(
              1,
              onCsTap != null
                  ? MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: onCsTap,
                        child: _linkText(row.csNumber),
                      ),
                    )
                  : _linkText(row.csNumber),
            ),
            _cell(2, Text(row.buyer, style: AppTextStyles.tableData)),
            _cell(3, Text(row.style, style: AppTextStyles.tableData)),
            _cell(4, _linkText(row.resolvedUsnNumber)),
            _cell(
              5,
              onItemTap != null && row.status == PriceQuotationStatus.approved
                  ? MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: onItemTap,
                        child: _leftText(row.itemName),
                      ),
                    )
                  : _leftText(row.itemName),
            ),
            _cell(6, _leftText(row.itemDescription)),
            _cell(7, Text(row.source, style: AppTextStyles.tableData)),
            _cell(8, _linkText(row.costPrice)),
            _cell(
              9,
              row.status != PriceQuotationStatus.approved ||
                      row.approvedPrice == '-'
                  ? Text('-', style: AppTextStyles.tableData)
                  : _linkText(row.approvedPrice),
            ),
            _cell(
              10,
              IntrinsicWidth(
                child: PriceQuotationStatusCell(
                  status: row.status,
                  approvedDate: row.approvedDate,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _leftText(String text) => Text(
    text,
    style: AppTextStyles.tableData,
    overflow: TextOverflow.ellipsis,
  );

  Widget _linkText(String text) => Text(
    text,
    style: AppTextStyles.tableData.copyWith(
      color: const Color(0xFF2084FF),
      decoration: TextDecoration.underline,
      decorationColor: const Color(0xFF2084FF),
    ),
  );

  Widget _cell(
    int index,
    Widget child, {
    Alignment alignment = Alignment.centerLeft,
  }) => _priceQuotationColumnSlot(
    _priceQuotationTableColumns[index],
    fits,
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Align(alignment: alignment, child: child),
    ),
    showLeftBorder: index > 0,
  );
}

class PriceQuotationStatusCell extends StatelessWidget {
  final PriceQuotationStatus status;
  final String? approvedDate;

  const PriceQuotationStatusCell({required this.status, this.approvedDate});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min, // CHANGED: only as wide as content
    mainAxisAlignment: MainAxisAlignment.start, // CHANGED: was end
    children: [
      Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start, // CHANGED: was end
          children: [
            Text(
              status.label,
              style: AppTextStyles.tableData.copyWith(color: status.color),
              overflow: TextOverflow.ellipsis,
            ),
            if (status == PriceQuotationStatus.approved)
              Text(
                approvedDate ?? '23 Nov, 2026',
                style: AppTextStyles.tableData.copyWith(
                  fontSize: 8,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class PriceQuotationApprovalTableWidget extends StatelessWidget {
  final List<PriceQuotationApprovalModel> rows;
  final void Function(PriceQuotationApprovalModel row)? onRowTap;

  const PriceQuotationApprovalTableWidget({
    super.key,
    required this.rows,
    this.onRowTap,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const baseTableWidth = 1588.0;
        final tableWidth = constraints.maxWidth < baseTableWidth
            ? baseTableWidth
            : constraints.maxWidth;
        final widthScale = tableWidth / baseTableWidth;
        return Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: tableWidth,
                child: Column(
                  children: [
                    _PriceQuotationApprovalHeader(widthScale: widthScale),
                    for (final row in rows)
                      _PriceQuotationApprovalDataRow(
                        row: row,
                        widthScale: widthScale,
                        onTap: onRowTap == null ? null : () => onRowTap!(row),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

final _approvalCellTextStyle = AppTextStyles.tableData.copyWith(
  fontSize: 14,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: AppColors.textPrimary,
);

final _approvalHeaderTextStyle = AppTextStyles.tableHeader.copyWith(
  fontSize: 14,
  fontWeight: FontWeight.w500,
  height: 1.2,
  color: AppColors.textSecondary,
);

const _approvalColumnWidths = [
  50.0,
  80.0,
  224.0,
  160.0,
  140.0,
  140.0,
  140.0,
  150.0,
  150.0,
  140.0,
  100.0,
  82.0,
];

class _PriceQuotationApprovalHeader extends StatelessWidget {
  final double widthScale;

  const _PriceQuotationApprovalHeader({required this.widthScale});

  static const _labels = [
    'Rank',
    'OAS',
    'Supplier Name',
    'Source',
    'Bid Price',
    'Negotiated Price',
    'Approved Price',
    'Approved Value',
    'P&L',
    'Offer Date',
    'Rating',
    'Comments',
  ];

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      color: AppColors.tableHeaderBg,
      border: Border(bottom: BorderSide(color: AppColors.border)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < _labels.length; index++)
          Container(
            width: _approvalColumnWidths[index] * widthScale,
            height: double.infinity,
            padding: const EdgeInsets.only(
              top: 10,
              right: 4,
              bottom: 10,
              left: 8,
            ),
            alignment: Alignment.centerLeft,
            decoration: index == 0
                ? null
                : const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: AppColors.border, width: 1),
                    ),
                  ),
            child: Text(_labels[index], style: _approvalHeaderTextStyle),
          ),
      ],
    ),
  );
}

class _PriceQuotationApprovalDataRow extends StatelessWidget {
  final PriceQuotationApprovalModel row;
  final double widthScale;
  final VoidCallback? onTap;

  const _PriceQuotationApprovalDataRow({
    required this.row,
    required this.widthScale,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tableRow = Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x0A000000))),
      ),
      child: Row(
        children: [
          _cell(0, Text(row.rank, style: _approvalCellTextStyle)),
          _cell(1, _OasCell(selected: row.oas)),
          _cell(
            2,
            Text(row.supplierName, style: _approvalCellTextStyle),
            left: true,
          ),
          _cell(3, Text(row.source, style: _approvalCellTextStyle)),
          _cell(4, Text(row.bidPrice, style: _approvalCellTextStyle)),
          _cell(5, Text(row.negotiatedPrice, style: _approvalCellTextStyle)),
          _cell(6, _approvalValue(row.approvedPrice)),
          _cell(7, _approvalValue(row.approvedValue)),
          _cell(8, _approvalValue(row.pnl)),
          _cell(9, Text(row.offerDate, style: _approvalCellTextStyle)),
          _cell(
            10,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.star, size: 16, color: Color(0xFFF59E0B)),
                const SizedBox(width: 4),
                Text(row.rating, style: _approvalCellTextStyle),
              ],
            ),
          ),
          _cell(
            11,
            row.hasComment
                ? const _ApprovalCommentCell()
                : Text('-', style: _approvalCellTextStyle),
          ),
        ],
      ),
    );

    return onTap == null ? tableRow : InkWell(onTap: onTap, child: tableRow);
  }

  Widget _cell(int index, Widget child, {bool left = false}) => Container(
    width: _approvalColumnWidths[index] * widthScale,
    height: 44,
    padding: const EdgeInsets.only(top: 10, right: 4, bottom: 10, left: 8),
    alignment: left ? Alignment.centerLeft : Alignment.center,
    decoration: index == 0
        ? null
        : const BoxDecoration(
            border: Border(left: BorderSide(color: Color(0x0A000000))),
          ),
    child: child,
  );

  Widget _approvalValue(String value) => Text(
    value,
    style: _approvalCellTextStyle.copyWith(
      color: value == '-' ? AppColors.textPrimary : const Color(0xFF16A34A),
    ),
  );
}

class _ApprovalCommentCell extends StatelessWidget {
  const _ApprovalCommentCell();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    height: 24,
    child: Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        const Icon(
          Icons.chat_bubble_outline,
          size: 18,
          color: AppColors.textPrimary,
        ),
        Positioned(
          right: -5,
          top: -4,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
            decoration: BoxDecoration(
              color: AppColors.statusAtRiskText,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '9+',
              style: AppTextStyles.badgeText.copyWith(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _OasCell extends StatelessWidget {
  final bool selected;

  const _OasCell({required this.selected});

  @override
  Widget build(BuildContext context) => Container(
    width: 18,
    height: 18,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: selected ? const Color(0xFF6046D8) : const Color(0xFFF21D16),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Icon(
      selected ? Icons.check : Icons.close,
      size: 13,
      color: Colors.white,
    ),
  );
}

// ═══════════════════════════════════════════════════════════════════
// AddPoSection + related widgets (unchanged)
// ═══════════════════════════════════════════════════════════════════
const double _poSlW = 48;
const double _poColorW = 160;
const double _poSizeW = 72;
const double _poOrderQtyW = 120;
const double _poActionW = 140;
const double _poRowHeight = 52;
const double _poMiniHeaderHeight = 40;

/// The three regions of an Add PO size-breakdown table. [left] (SL, Color)
/// and [right] (Order Qty, Action) stay pinned while [sizes] scrolls
/// horizontally.
enum _PoPane { left, sizes, right }

const double _poFieldNumberW = 180;
const double _poFieldDestinationW = 190;
const double _poFieldDateW = 150;
const double _poFieldUploadW = 210;
const double _poFieldContractNumberW = 190;

class PoColorRow {
  String? color;
  String item = '';

  /// Whether any size cell was filled as of the last build; lets the table
  /// rebuild only when that flips (see AddPoSectionState._qtyChanged).
  bool hadSizeQty = false;
  bool manualOrderQty = false;
  final TextEditingController orderQty = TextEditingController();
  final FocusNode orderQtyFocus = FocusNode();
  final Map<String, TextEditingController> sizeQty;

  /// One node per size cell so the arrow keys can hand focus from one cell
  /// of the breakdown grid to the next.
  final Map<String, FocusNode> sizeFocus;

  /// The colour's Order Qty as booked with "Add size later" (a saved,
  /// size-less matrix entry), or null. Once sizes are added the size
  /// breakdown has to add up to it — see AddPoSectionState.validate.
  int? bookedQty;

  PoColorRow({required List<String> sizes})
    : sizeQty = {for (final s in sizes) s: TextEditingController()},
      sizeFocus = {for (final s in sizes) s: FocusNode()};

  void addSize(String size) {
    sizeQty.putIfAbsent(size, () => TextEditingController());
    sizeFocus.putIfAbsent(size, () => FocusNode());
  }

  /// [includeColor] is false for the row-level copy icon: duplicating a
  /// color row carries the quantities over but leaves "Color" blank, so the
  /// same color is never copied into the new row.
  PoColorRow copy({bool includeColor = true, bool includeQuantities = true}) {
    final r = PoColorRow(sizes: sizeQty.keys.toList())
      ..color = includeColor ? color : null
      ..item = includeColor ? item : '';
    if (includeQuantities) {
      r.orderQty.text = orderQty.text;
      r.manualOrderQty = manualOrderQty;
      for (final entry in sizeQty.entries) {
        r.sizeQty[entry.key]!.text = entry.value.text;
      }
    }
    return r;
  }

  void dispose() {
    orderQty.dispose();
    orderQtyFocus.dispose();
    for (final c in sizeQty.values) {
      c.dispose();
    }
    for (final node in sizeFocus.values) {
      node.dispose();
    }
  }
}

class PoGroup {
  int? existingPoId;

  /// The stored PO's version (0 for a card not saved yet).
  int version = 0;

  /// The stored PO's [PoStatus] ('' for a card not saved yet, which saves
  /// as a Draft). Decides what the card may still change — see
  /// [canEditCore] / [isLocked].
  String status = '';
  String approvedByName = '';
  DateTime? approvedAt;
  String decisionComment = '';

  /// AI Extract source file (name + hosted URL) and the fields it filled.
  String sourceFileName = '';
  String sourceFileUrl = '';
  Set<String> aiFields = {};

  final TextEditingController poNumber = TextEditingController();

  /// This PO's own price per piece — PO value = PO qty × PO FOB.
  final TextEditingController poFob = TextEditingController();
  final TextEditingController destination = TextEditingController();
  final TextEditingController salesContractNumber = TextEditingController();
  DateTime? pcdDate;
  DateTime? shipDate;

  /// The dates as the stored PO holds them (null on a card not saved yet),
  /// so a past date that was already saved — an order shipped long ago —
  /// is not questioned again on every edit (see pastDateWarnings).
  DateTime? savedPcdDate;
  DateTime? savedShipDate;
  String? poSheetFileName;
  String? poSheetFileSizeLabel;
  String? poSheetUrl;
  bool poSheetUploading = false;
  String? salesContractFileName;
  String? salesContractFileSizeLabel;
  String? salesContractUrl;
  bool salesContractUploading = false;
  final List<PoColorRow> colorRows = [];

  /// The size columns this PO card shows, or null to show every size of the
  /// order (AddPoSection.sizes). Set only for POs read by Auto Extract with
  /// [AddPoSection.sizesPerPo], so a sheet holding several POs with different
  /// size ranges gives each card only its own sizes.
  List<String>? sizes;
  // Populated by AddPoSectionState.validate() with only the first unfilled
  // required field in this group (same "one at a time" behaviour as the
  // New Order form's own top-level fields) — see that method's doc comment.
  final Map<String, String> errors = {};

  PoGroup({required List<String> sizes, required int colorRowCount}) {
    for (var i = 0; i < colorRowCount; i++) {
      colorRows.add(PoColorRow(sizes: sizes));
    }
  }

  bool get isSaved => (existingPoId ?? 0) != 0;

  /// PO number, PO FOB and the qty breakdown may be changed here: a new
  /// card, a Draft, or a Rejected PO (saving that puts it back to Draft).
  /// An approved PO changes those through an edit request.
  bool get canEditCore => !isSaved || PoStatus.isFullyEditable(status);

  /// Nothing may change: awaiting Audit, superseded or cancelled.
  bool get isLocked => isSaved && PoStatus.isLocked(status);

  /// Approved / edit requested: only ship date, PCD, destination and the
  /// attachments apply directly.
  bool get isLogisticsOnly => isSaved && PoStatus.isLogisticsOnly(status);

  bool get canDelete => !isSaved || PoStatus.canDelete(status);

  /// The PO number was read from the buyer's PO file by Auto Extract: it
  /// stays as the file says (read-only), so the saved PO always matches its
  /// source document. A number typed in by hand stays editable. When the
  /// extraction found no number, the field is open for typing.
  bool get poNumberFromAi => aiFields.contains('poNumber');

  /// The PO number field accepts typing.
  bool get canEditPoNumber => canEditCore && !poNumberFromAi;

  /// [includePoNumber] is false when a new PO card is seeded from an existing
  /// one: every other field carries over, but the PO number must stay unique.
  /// [includeQuantities] is false in the same case, so the size breakdown and
  /// order quantities start empty while the colors carry over.
  PoGroup copy({bool includePoNumber = true, bool includeQuantities = true}) {
    final g = PoGroup(sizes: const [], colorRowCount: 0)
      ..poNumber.text = includePoNumber ? poNumber.text : ''
      ..poFob.text = poFob.text
      ..destination.text = destination.text
      ..salesContractNumber.text = salesContractNumber.text
      ..pcdDate = pcdDate
      ..shipDate = shipDate
      ..poSheetFileName = poSheetFileName
      ..poSheetFileSizeLabel = poSheetFileSizeLabel
      ..poSheetUrl = poSheetUrl
      ..salesContractFileName = salesContractFileName
      ..salesContractFileSizeLabel = salesContractFileSizeLabel
      ..salesContractUrl = salesContractUrl;
    for (final row in colorRows) {
      g.colorRows.add(row.copy(includeQuantities: includeQuantities));
    }
    return g;
  }

  void dispose() {
    poNumber.dispose();
    poFob.dispose();
    destination.dispose();
    salesContractNumber.dispose();
    for (final row in colorRows) {
      row.dispose();
    }
  }
}

class AddPoSection extends StatefulWidget {
  final List<String> sizes;

  /// Demo only (the widget catalogue): with no [colours], offer the sample
  /// colours. Real pages leave this off, so an order with no colours has no
  /// colour to pick in the PO table.
  final bool useMockColours;
  final List<String> colours;
  final List<String> destinations;

  /// Consignee per destination (from the buyer's shipping destinations),
  /// shown under the Destination dropdown once one is picked.
  final Map<String, String> consignees;
  final Future<PoFileUploadResult?> Function()? onPickFile;
  final List<PoOrderBook> initialPurchaseOrders;

  /// Called when the last remaining PO card in this section is deleted, so
  /// the page can drop the whole Add PO block. When null the section always
  /// keeps one card.
  final VoidCallback? onDeleteSection;

  /// Called before a PO card that is already stored on the server is
  /// removed, so the page can delete it there too (DELETE /po-orderbook/:id).
  /// Returning false aborts the removal and leaves the card in place.
  final Future<bool> Function(int poId)? onDeleteSavedPo;

  /// The order is booked with "Add size later" (OrderBook.sizeLater): the
  /// table shows only Colour and Order Qty, no size columns, and each colour
  /// row is saved as one size-less matrix entry with qty = Order Qty.
  final bool sizeLater;

  /// Each PO in [initialPurchaseOrders] shows only the sizes its own matrix
  /// uses (see [PoGroup.sizes]) instead of every size in [sizes]. Used for
  /// Auto Extract results; POs added by hand still get every size.
  final bool sizesPerPo;

  const AddPoSection({
    super.key,
    this.sizes = const [],
    this.colours = const [],
    this.useMockColours = false,
    this.destinations = const [],
    this.consignees = const {},
    this.onPickFile,
    this.initialPurchaseOrders = const [],
    this.onDeleteSection,
    this.onDeleteSavedPo,
    this.sizeLater = false,
    this.sizesPerPo = false,
  });

  @override
  State<AddPoSection> createState() => AddPoSectionState();
}

class PoFileUploadResult {
  final String url;
  final String fileName;
  final String sizeLabel;

  const PoFileUploadResult({
    required this.url,
    required this.fileName,
    required this.sizeLabel,
  });
}

class AddPoSectionState extends State<AddPoSection> {
  static const List<String> _defaultSizes = ['XS', 'S', 'M', 'L', 'XL'];

  bool get _isLaptop => Responsive.getDeviceType(context) == DeviceType.laptop;

  double get _slW => _isLaptop ? 36 : _poSlW;
  double get _colorW => _isLaptop ? 120 : _poColorW;
  double get _sizeW => _isLaptop ? 56 : _poSizeW;
  double get _orderQtyW => _isLaptop ? 90 : _poOrderQtyW;
  double get _actionW => _isLaptop ? 105 : _poActionW;

  double get _rowH => _isLaptop ? 38 : _poRowHeight;
  double get _miniHeaderH => _isLaptop ? 30 : _poMiniHeaderHeight;

  double get _fieldNumberW => _isLaptop ? 130 : _poFieldNumberW;
  double get _fieldDestinationW => _isLaptop ? 130 : _poFieldDestinationW;
  double get _fieldDateW => _isLaptop ? 100 : _poFieldDateW;
  double get _fieldUploadW => _isLaptop ? 175 : _poFieldUploadW;
  double get _fieldContractNumberW => _isLaptop ? 135 : _poFieldContractNumberW;

  double get _cardPadding => _isLaptop ? 10 : 16;
  double get _titleFont => _isLaptop ? 14 : 18;
  double get _plusButtonSize => _isLaptop ? 18 : 24;
  double get _tableWrapperPad => _isLaptop ? 8 : 12;

  double get _bodyFont => _isLaptop ? 11 : 14;
  double get _headerFont => _isLaptop ? 10 : 12;

  double get _actionIconSize => _isLaptop ? 14 : 20;
  double get _actionSlotSize => _isLaptop ? 20 : 24;
  double get _actionGap => _isLaptop ? 6 : 12;

  double get _smallAddCircle => _isLaptop ? 20 : 24;

  double get _fieldGap => _isLaptop ? 8 : 16;
  double get _headerGap => _isLaptop ? 12 : 20;
  double get _innerGap => _isLaptop ? 14 : 24;
  double get _groupGap => _isLaptop ? 12 : 20;
  double get _cellPadH => _isLaptop ? 4 : 8;

  TextStyle get _hintStyle => AppTextStyles.dropdownLabel.copyWith(
    fontSize: _isLaptop ? 10 : 12,
    fontWeight: FontWeight.w400,
    color: const Color(0xFF9F9F9F),
  );

  late List<String> _sizes;

  final List<PoGroup> _groups = [];

  List<String> get _effectiveSizes => widget.sizeLater
      ? const []
      : widget.sizes.isNotEmpty
      ? widget.sizes
      : _defaultSizes;

  // The buyer's shipping destinations (#1850). Only the widget catalogue
  // demo (useMockColours) falls back to sample ones; a real buyer with none
  // set offers none.
  List<String> get _effectiveDestinations => widget.destinations.isNotEmpty
      ? widget.destinations
      : (widget.useMockColours ? mockPoDestinations : const <String>[]);

  /// [_effectiveDestinations] plus [current] when a stored PO's destination
  /// isn't one of the buyer's: it stays selectable (warn, don't block).
  List<String> _destinationOptions(String current) {
    final options = _effectiveDestinations;
    if (current.isEmpty || options.contains(current)) return options;
    return [...options, current];
  }

  /// Whether [current] is a destination the buyer doesn't list. Only known
  /// once the buyer's destinations are loaded.
  bool _isForeignDestination(String current) =>
      current.isNotEmpty &&
      widget.destinations.isNotEmpty &&
      !widget.destinations.contains(current);

  /// The line under the Destination dropdown: the picked destination's
  /// consignee, or an amber note when it isn't one of the buyer's.
  Widget _destinationNote(String current) {
    String? text;
    var color = AppColors.textSecondary;
    if (_isForeignDestination(current)) {
      text = "Not one of the buyer's shipping destinations";
      color = AppColors.statusAtRiskText;
    } else {
      final consignee = widget.consignees[current];
      if (consignee != null && consignee.isNotEmpty) {
        text = 'Consignee: $consignee';
      }
    }
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: SizedBox(
        width: _fieldDestinationW,
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: _isLaptop ? 10 : 12, color: color),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();

    _sizes = List.of(_effectiveSizes);

    if (widget.initialPurchaseOrders.isEmpty) {
      _groups.add(_newGroupForCurrentBreakdown());
    } else {
      for (final po in widget.initialPurchaseOrders) {
        _groups.add(_groupFromPurchaseOrder(po));
      }
    }
  }

  /// The page's size list changed (Size popup, "Add size later", or a
  /// Department / Product Category change pruning sizes). The size columns
  /// are updated in place so every PO's number, dates, colours and the
  /// quantities of the sizes still present are kept — the page no longer
  /// has to swap this section's key (which wiped everything) to show them.
  @override
  void didUpdateWidget(covariant AddPoSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = _effectiveSizes;
    if (listEquals(next, _sizes)) return;

    final nextSet = next.toSet();
    final removed = _sizes.where((s) => !nextSet.contains(s)).toSet();
    _sizes = List.of(next);

    // Cells of a removed size are still attached to the fields being
    // rebuilt this frame, so they're disposed after it.
    final stale = <ChangeNotifier>[];
    for (final group in _groups) {
      final own = group.sizes;
      if (own != null) {
        // Auto Extract card: keeps its own columns, minus any size the
        // order no longer has (as the old rebuild did).
        own.removeWhere(removed.contains);
        if (own.isEmpty) group.sizes = null;
      }
      final shown = group.sizes ?? _sizes;
      for (final row in group.colorRows) {
        final hadSizes = _hasSizeQty(row);
        for (final size in removed) {
          final c = row.sizeQty.remove(size);
          if (c != null) stale.add(c);
          final f = row.sizeFocus.remove(size);
          if (f != null) stale.add(f);
        }
        for (final size in shown) {
          row.addSize(size);
        }
        final has = _hasSizeQty(row);
        if (hadSizes && has && !row.manualOrderQty) {
          row.orderQty.text = '${_rowSizeTotal(row)}';
        }
        row.hadSizeQty = has;
      }
    }
    if (stale.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final n in stale) {
          n.dispose();
        }
      });
    }
  }

  /// Sizes holding a quantity in any PO of this section, so the page can
  /// keep them when a Department / Product Category change prunes sizes.
  Set<String> get sizesWithQty => {
    for (final group in _groups)
      for (final row in group.colorRows)
        for (final entry in row.sizeQty.entries)
          if ((int.tryParse(entry.value.text.trim()) ?? 0) > 0) entry.key,
  };

  PoGroup _groupFromPurchaseOrder(PoOrderBook po) {
    // One table row per colour row of the matrix — its colour plus item
    // (PoOrderBookMatrixEntry.rowKey). Rows entered by hand have no item,
    // so this is one row per colour as before; a PO sheet with two items in
    // the same colour (Auto Extract) gets two rows of that colour.
    final rowEntries = <String, PoOrderBookMatrixEntry>{
      for (final entry in po.matrix)
        if (entry.colour.isNotEmpty) entry.rowKey: entry,
    };
    final colours = rowEntries.values.toList();

    // With sizesPerPo, only the order sizes this PO's matrix actually uses
    // (kept in the order's size order). A PO with no size split keeps every
    // size so its breakdown can still be entered.
    final usedSizes = {
      for (final entry in po.matrix)
        if (entry.size.isNotEmpty) entry.size,
    };
    final poSizes = widget.sizesPerPo
        ? _sizes.where(usedSizes.contains).toList()
        : const <String>[];

    final group =
        PoGroup(
            sizes: poSizes.isEmpty ? _sizes : poSizes,
            colorRowCount: colours.isEmpty ? 1 : colours.length,
          )
          ..sizes = poSizes.isEmpty ? null : poSizes
          ..existingPoId = po.id
          ..version = po.meta.version
          ..status = po.id == 0 ? '' : po.status
          ..approvedByName = po.workflow.approvedByName
          ..approvedAt = po.workflow.approvedAt
          ..decisionComment = po.workflow.decisionComment
          ..sourceFileName = po.sourceFileName
          ..sourceFileUrl = po.sourceFileUrl
          ..aiFields = {...po.aiFields}
          ..poFob.text = po.poFob == 0 ? '' : _fobText(po.poFob)
          ..poNumber.text = po.poNumber
          ..destination.text = po.destination
          ..salesContractNumber.text = po.salesContractNumber
          ..pcdDate = DateTime.tryParse(po.pcd)
          ..shipDate = DateTime.tryParse(po.shipDate)
          ..savedPcdDate = DateTime.tryParse(po.pcd)
          ..savedShipDate = DateTime.tryParse(po.shipDate)
          ..poSheetUrl = po.poSheet
          ..poSheetFileName = po.poSheet.isEmpty
              ? null
              : po.poSheet.split('/').last
          ..salesContractUrl = po.salesContract
          ..salesContractFileName = po.salesContract.isEmpty
              ? null
              : po.salesContract.split('/').last;

    for (var index = 0; index < colours.length; index++) {
      final first = colours[index];
      final row = group.colorRows[index]
        ..color = first.colour
        ..item = first.item;

      for (final entry in po.matrix.where(
        (entry) => entry.rowKey == first.rowKey,
      )) {
        row.sizeQty[entry.size]?.text = '${entry.qty}';
        row.orderQty.text = '${entry.orderQty}';
        if (entry.size.isEmpty) row.bookedQty = entry.orderQty;
      }
      row.hadSizeQty = _hasSizeQty(row);
      row.manualOrderQty =
          row.hadSizeQty &&
          row.bookedQty == null &&
          (int.tryParse(row.orderQty.text.trim()) ?? 0) != _rowSizeTotal(row);
    }

    return group;
  }

  PoGroup _newGroupForCurrentBreakdown() =>
      PoGroup(sizes: _sizes, colorRowCount: 1);

  static String _fobText(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  /// PO value of [group] as entered: PO qty × PO FOB.
  double _poValueOf(PoGroup group) =>
      _orderQtyTotal(group) * (double.tryParse(group.poFob.text.trim()) ?? 0);

  /// The size columns [group]'s card shows: its own (Auto Extract, see
  /// [PoGroup.sizes]) or every size of the order.
  List<String> _sizesFor(PoGroup group) => group.sizes ?? _sizes;

  /// Keyed by the group itself rather than its index — deleting a card
  /// shifts every index after it, which would hand the next group the
  /// removed one's controller.
  final Map<PoGroup, ScrollController> _sizeScrollControllers = {};

  ScrollController _sizeScrollControllerFor(int groupIndex) {
    return _sizeScrollControllers.putIfAbsent(
      _groups[groupIndex],
      ScrollController.new,
    );
  }

  @override
  void dispose() {
    for (final group in _groups) {
      group.dispose();
    }

    for (final controller in _sizeScrollControllers.values) {
      controller.dispose();
    }

    _qtyTick.dispose();
    super.dispose();
  }

  /// Bumped on every qty keystroke: only the totals listen to it, so typing a
  /// quantity no longer rebuilds the whole table.
  final ValueNotifier<int> _qtyTick = ValueNotifier(0);

  /// Size edits keep the automatic total current until Order Qty is manually
  /// overridden while a size breakdown exists. Manual overrides remain
  /// independent of the size breakdown.
  void _qtyChanged(PoColorRow row, {bool orderQtyEdited = false}) {
    if (orderQtyEdited &&
        _hasSizeQty(row) &&
        row.bookedQty == null) {
      if (!row.manualOrderQty) {
        row.manualOrderQty = true;
        setState(() {});
        return;
      }
    }

    final has = _hasSizeQty(row);
    if (has && !row.manualOrderQty) {
      final total = '${_rowSizeTotal(row)}';
      if (row.orderQty.text != total) row.orderQty.text = total;
    }
    if (has != row.hadSizeQty) {
      row.hadSizeQty = has;
      setState(() {});
    } else {
      _qtyTick.value++;
    }
  }

  List<PoOrderBook> buildPoOrderBooks({
    required int orderBookId,
    required int buyerId,
  }) {
    final result = <PoOrderBook>[];

    for (final group in _groups) {
      final poNumber = group.poNumber.text.trim();

      if (poNumber.isEmpty) {
        continue;
      }

      final matrix = <PoOrderBookMatrixEntry>[];

      for (final row in group.colorRows) {
        final colour = row.color?.trim() ?? '';

        if (colour.isEmpty) {
          continue;
        }

        final orderQty = int.tryParse(row.orderQty.text.trim()) ?? 0;

        final sizeQtys = {
          for (final entry in row.sizeQty.entries)
            entry.key: int.tryParse(entry.value.text.trim()) ?? 0,
        };

        final hasSizeQty = sizeQtys.values.any((qty) => qty > 0);

        if (!hasSizeQty && orderQty <= 0) {
          continue;
        }

        // "Add size later": no size columns, so the colour is booked as one
        // size-less entry carrying its whole Order Qty (qty too, so totals
        // that sum qty — the Capacity Board — still count these pieces).
        if (sizeQtys.isEmpty) {
          matrix.add(
            PoOrderBookMatrixEntry(
              colour: colour,
              item: row.item,
              size: '',
              qty: orderQty,
              orderQty: orderQty,
            ),
          );
          continue;
        }

        sizeQtys.forEach((size, qty) {
          if (!hasSizeQty || qty > 0) {
            matrix.add(
              PoOrderBookMatrixEntry(
                colour: colour,
                item: row.item,
                size: size,
                qty: qty,
                orderQty: orderQty,
              ),
            );
          }
        });
      }

      result.add(
        PoOrderBook(
          meta: PoOrderBookRecordMeta(
            id: group.existingPoId ?? 0,
            version: group.version < 1 ? 1 : group.version,
          ),
          poFob: double.tryParse(group.poFob.text.trim()) ?? 0,
          sourceFileName: group.sourceFileName,
          sourceFileUrl: group.sourceFileUrl,
          aiFields: group.aiFields,
          workflow: PoWorkflow(status: group.status),
          orderBookId: orderBookId,
          buyerId: buyerId,
          poNumber: poNumber,
          destination: group.destination.text.trim(),
          pcd: _isoDate(group.pcdDate),
          shipDate: _isoDate(group.shipDate),
          poSheet: group.poSheetUrl ?? '',
          salesContractNumber: group.salesContractNumber.text.trim(),
          salesContract: group.salesContractUrl ?? '',
          matrix: matrix,
        ),
      );
    }

    return result;
  }

  String _isoDate(DateTime? date) {
    if (date == null) {
      return '';
    }

    final mm = date.month.toString().padLeft(2, '0');
    final dd = date.day.toString().padLeft(2, '0');

    return '${date.year}-$mm-$dd';
  }

  void renameColour(String oldName, String newName) {
    setState(() {
      for (final group in _groups) {
        for (final row in group.colorRows) {
          if (row.color == oldName) {
            row.color = newName;
          }
        }
      }
    });
  }

  /// Drops every row of [name] (its colour, sizes and order qty) from every
  /// PO table, leaving the other colours' rows untouched. A PO left with no
  /// rows gets one blank row back so the table never collapses to nothing.
  void removeColour(String name) {
    setState(() {
      for (final group in _groups) {
        group.colorRows.removeWhere((row) {
          if (row.color != name) return false;
          row.dispose();
          return true;
        });
        if (group.colorRows.isEmpty) {
          group.colorRows.add(PoColorRow(sizes: _sizesFor(group)));
        }
      }
    });
  }

  bool validate() {
    var allValid = true;

    setState(() {
      for (final group in _groups) {
        final checks = <String, (bool, String)>{
          'poNumber': (
            group.poNumber.text.trim().isEmpty,
            'Please enter a PO number',
          ),
          'poFob': _poFobMissing(group),
          'destination': (
            group.destination.text.trim().isEmpty,
            'Please select a destination',
          ),
          // Ship date is checked before the PCD date because it has to be
          // filled in first (the PCD field stays locked until it is).
          'shipDate': (group.shipDate == null, 'Please select a ship date'),
          'pcdDate': (
            group.pcdDate == null ||
                (group.shipDate != null &&
                    DateUtils.dateOnly(
                      group.pcdDate!,
                    ).isAfter(DateUtils.dateOnly(group.shipDate!))),
            group.pcdDate == null
                ? 'Please select a PCD date'
                : 'PCD date cannot be after the ship date',
          ),
          'poSheet': (
            group.poSheetUrl == null || group.poSheetUrl!.isEmpty,
            'Please upload a PO sheet',
          ),
          'salesContractNumber': (
            group.salesContractNumber.text.trim().isEmpty,
            'Please enter a sales contract number',
          ),
          'salesContract': (
            group.salesContractUrl == null || group.salesContractUrl!.isEmpty,
            'Please upload a sales contract',
          ),
          // Every colour row in the PO table must name its colour.
          'colour': (
            group.colorRows.any((row) => (row.color ?? '').trim().isEmpty),
            'Please select a color for every row',
          ),
          'breakdown': _breakdownMismatch(group),
        };

        final firstFailure = checks.entries.firstWhere(
          (entry) => entry.value.$1,
          orElse: () => const MapEntry('', (false, '')),
        );

        group.errors.clear();

        if (firstFailure.value.$1) {
          group.errors[firstFailure.key] = firstFailure.value.$2;
          allValid = false;
        }
      }
    });

    return allValid;
  }

  /// The Ship Dates and PCDs set before today on this table's POs, one line
  /// each ("PO 6545: Ship Date 09/11/2026"). Only new or changed dates: one
  /// still as the stored PO holds it is not listed. The page asks the user
  /// to confirm these rather than refusing them, since a PO can be entered
  /// late.
  List<String> pastDateWarnings() {
    final today = DateUtils.dateOnly(DateTime.now());
    bool isNewPast(DateTime? date, DateTime? saved) =>
        date != null &&
        DateUtils.dateOnly(date).isBefore(today) &&
        (saved == null || !DateUtils.isSameDay(date, saved));
    String day(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
    return [
      for (final group in _groups)
        if (group.poNumber.text.trim().isNotEmpty && !group.isLocked) ...[
          if (isNewPast(group.shipDate, group.savedShipDate))
            'PO ${group.poNumber.text.trim()}: Ship Date ${day(group.shipDate!)}',
          if (isNewPast(group.pcdDate, group.savedPcdDate))
            'PO ${group.poNumber.text.trim()}: PCD ${day(group.pcdDate!)}',
        ],
    ];
  }

  /// Checks only what a PO needs before it can be approved — a PO FOB above
  /// 0 and a full size breakdown — leaving the other required fields to
  /// [validate]. For pages that save POs without the full check (Add PO,
  /// Convert Costing). Mirrors backend2's models.PoApprovalProblem.
  bool validateForApproval() {
    var allValid = true;
    setState(() {
      for (final group in _groups) {
        group.errors
          ..remove('poFob')
          ..remove('breakdown');
        if (group.poNumber.text.trim().isEmpty) continue;
        for (final entry in {
          'poFob': _poFobMissing(group),
          'breakdown': _breakdownMismatch(group),
        }.entries) {
          if (entry.value.$1) {
            group.errors[entry.key] = entry.value.$2;
            allValid = false;
            break;
          }
        }
      }
    });
    return allValid;
  }

  /// A PO is costed and valued on its own FOB, so one that can still be
  /// edited needs it above 0 (backend2 won't approve it otherwise).
  (bool, String) _poFobMissing(PoGroup group) {
    if (!group.canEditCore) return (false, '');
    final fob = double.tryParse(group.poFob.text.trim()) ?? 0;
    return (fob <= 0, 'Please enter a PO FOB above 0');
  }

  /// Giving the size breakdown of a colour booked with "Add size later"
  /// ([PoColorRow.bookedQty]) must split exactly the qty that was booked,
  /// not quietly change the order quantity. A colour with only a typed
  /// Order Qty (no size quantities) is allowed.
  (bool, String) _breakdownMismatch(PoGroup group) {
    if (_sizesFor(group).isEmpty) return (false, '');
    for (final row in group.colorRows) {
      final booked = row.bookedQty;
      if (booked == null || (row.color ?? '').isEmpty) continue;
      final total = _rowSizeTotal(row);
      if (total != booked) {
        return (
          true,
          'Size breakdown for ${row.color} must total $booked '
              '(booked qty) — currently $total',
        );
      }
    }
    return (false, '');
  }

  double _miniTableWidth(PoGroup group) {
    return _slW +
        _colorW +
        (_sizesFor(group).length * _sizeW) +
        _orderQtyW +
        _actionW;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
      );
  }

  void _addPoGroup() {
    setState(() {
      // A new PO card carries everything over from the last one except the
      // PO number and the size / order quantities, which start empty.
      final group = _groups.isEmpty
          ? _newGroupForCurrentBreakdown()
          : _groups.last.copy(includePoNumber: false, includeQuantities: false);
      // PoGroup.copy doesn't carry PoGroup.sizes, so a card added by hand
      // shows every size; give its rows any cells an extracted PO lacked.
      for (final row in group.colorRows) {
        for (final size in _sizes) {
          row.addSize(size);
        }
      }
      _groups.add(group);
    });
  }

  /// True while this card can be removed: either another card is left behind
  /// it, or the page handed us [AddPoSection.onDeleteSection] and can drop
  /// the whole block.
  bool get _canDeletePoGroup =>
      _groups.length > 1 || widget.onDeleteSection != null;

  /// [group]'s bin is shown: the section allows removing a card and the PO
  /// itself may be deleted (only Draft / Rejected, or not saved yet).
  bool _canDeleteGroup(PoGroup group) => _canDeletePoGroup && group.canDelete;

  /// Deletes one whole PO card — its fields and its entire size breakdown.
  /// A card that was already saved is deleted on the server first (via
  /// [AddPoSection.onDeleteSavedPo]); removing the last card hands off to
  /// [AddPoSection.onDeleteSection].
  Future<void> _deletePoGroup(int groupIndex) async {
    if (!_canDeletePoGroup) return;

    final group = _groups[groupIndex];
    if (!group.canDelete) {
      _toast(
        'An approved PO can\'t be deleted — request a cancellation instead',
      );
      return;
    }
    final poNumber = group.poNumber.text.trim();
    final label = poNumber.isEmpty ? 'this PO' : poNumber;

    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to delete $label?\n'
          'This removes the PO and its whole size breakdown.',
    );

    if (confirmed != true || !mounted) return;

    // The list can have changed while the dialog was open, so re-find the
    // card by identity instead of trusting the captured index.
    final currentIndex = _groups.indexOf(group);
    if (currentIndex < 0) return;

    final savedId = group.existingPoId;
    final deleteSaved = widget.onDeleteSavedPo;

    if (savedId != null && savedId != 0 && deleteSaved != null) {
      final deleted = await deleteSaved(savedId);
      if (!mounted || !deleted) return;
      if (!_groups.contains(group)) return;
    }

    final scrollController = _sizeScrollControllers.remove(group);

    setState(() {
      _groups.remove(group);
      group.dispose();
    });

    // The scroll view holding it is gone as of the rebuild above, so the
    // controller can only be disposed once that frame has been laid out.
    if (scrollController != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => scrollController.dispose(),
      );
    }

    if (_groups.isEmpty) {
      widget.onDeleteSection?.call();
    }
  }

  Future<void> _pickPoFile({
    required ValueChanged<bool> onUploading,
    required ValueChanged<PoFileUploadResult> onPicked,
  }) async {
    final picker = widget.onPickFile;

    if (picker == null) {
      return;
    }

    onUploading(true);

    try {
      final result = await picker();

      if (result != null) {
        onPicked(result);
      }
    } catch (_) {
      _toast('Failed to upload file');
    } finally {
      if (mounted) {
        onUploading(false);
      }
    }
  }

  /// The ✕ on an attached PO Sheet / Sales Contract: asks first, and only on
  /// "yes" runs [clear], which empties the file so the upload prompt comes
  /// back and a replacement can be chosen. [label] names the file in the
  /// question. The file itself stays in storage; the PO just stops pointing
  /// at it, and saving needs a new one (both fields are required).
  Future<void> _confirmRemovePoFile({
    required String label,
    required VoidCallback clear,
  }) async {
    final confirmed = await showConfirmationPopup(
      context,
      message:
          'Are you sure you want to remove the current $label?\n'
          'You will need to upload a new file before saving.',
    );
    if (confirmed != true || !mounted) return;
    setState(clear);
  }

  void _addColorRow(int groupIndex) {
    setState(() {
      final group = _groups[groupIndex];
      group.colorRows.add(PoColorRow(sizes: _sizesFor(group)));
    });
  }

  void _duplicateColorRow(int groupIndex, int rowIndex) {
    setState(() {
      final rows = _groups[groupIndex].colorRows;

      rows.insert(rowIndex + 1, rows[rowIndex].copy(includeColor: false));
    });
  }

  void _deleteColorRow(int groupIndex, int rowIndex) {
    if (rowIndex == 0) {
      return;
    }

    setState(() {
      final rows = _groups[groupIndex].colorRows;

      rows[rowIndex].dispose();
      rows.removeAt(rowIndex);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < _groups.length; i++) ...[
          if (i != 0) SizedBox(height: _groupGap),
          _buildPoCard(i),
        ],
      ],
    );
  }

  Widget _buildPoCard(int groupIndex) {
    return Container(
      padding: EdgeInsets.all(_cardPadding),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                _groups[groupIndex].isSaved ? 'PO' : 'Add PO',
                style: AppTextStyles.pageTitle.copyWith(fontSize: _titleFont),
              ),
              SizedBox(width: _isLaptop ? 8 : 10),
              Tooltip(
                message: 'Add a new PO',
                child: SmallAddCircleButton(
                  size: _plusButtonSize,
                  onTap: _addPoGroup,
                ),
              ),
              SizedBox(width: _isLaptop ? 8 : 10),
              // A card not saved yet has no status: saving decides it
              // (Approved with the order, or Pending Approval once the order
              // has a cost sheet).
              if (_groups[groupIndex].isSaved)
                PoStatusPill(status: _groups[groupIndex].status)
              else
                Tooltip(
                  message:
                      'Saved with the order it is approved; added after the cost sheet it goes to Audit',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'New',
                      style: AppTextStyles.badgeText.copyWith(
                        color: const Color(0xFF4B5563),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              const Spacer(),
              if (_canDeleteGroup(_groups[groupIndex])) ...[
                Tooltip(
                  message: 'Delete this PO',
                  child: IconButton(
                    onPressed: () => _deletePoGroup(groupIndex),
                    // Same bin icon the Action column uses.
                    icon: Image.asset(
                      'assets/icons/delete.png',
                      width: _isLaptop ? 18 : 22,
                      height: _isLaptop ? 18 : 22,
                      fit: BoxFit.contain,
                      color: const Color(0xFFE31E24),
                      colorBlendMode: BlendMode.srcIn,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    splashRadius: _isLaptop ? 18 : 22,
                  ),
                ),
              ],
            ],
          ),
          if (_lockNote(_groups[groupIndex]) case final note?) ...[
            SizedBox(height: _isLaptop ? 6 : 8),
            note,
          ],
          SizedBox(height: _headerGap),
          _buildGroupCard(groupIndex),
        ],
      ),
    );
  }

  /// The AI marker inside an Auto Extract PO number field.
  Widget _aiPoNumberBadge() => Tooltip(
    message: 'Read from the PO file by Auto Extract — not editable',
    child: Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Icon(
        Icons.auto_awesome,
        size: _isLaptop ? 12 : 16,
        color: AppColors.primary,
      ),
    ),
  );

  /// The short note shown on, and when clicking, a locked PO's field.
  String _lockedMessage(PoGroup group) =>
      'Locked — PO is ${PoStatus.label(group.status)} and can\'t be edited';

  /// Why some of [group]'s fields are read-only, and the AI Extract source.
  Widget? _lockNote(PoGroup group) {
    final lines = <String>[];
    if (group.isLogisticsOnly) {
      lines.add(
        'Approved${group.approvedByName.isEmpty ? '' : ' by ${group.approvedByName} · ${poDateTime(group.approvedAt)}'}. '
        'Ship date, PCD, destination and attachments can be edited here; '
        'PO number, PO FOB and qty changes need an edit request (Request Change on the order details page).',
      );
    } else if (group.isLocked) {
      lines.add(
        group.status == PoStatus.pendingApproval
            ? 'Waiting for Audit approval — the PO can\'t be edited until it is decided.'
            : group.status == PoStatus.pendingCeo
            ? 'Audit approved — waiting for CEO approval; the PO can\'t be edited until it is decided.'
            : 'This PO is ${PoStatus.label(group.status).toLowerCase()} and can\'t be edited.',
      );
    } else if (group.status == PoStatus.rejected) {
      lines.add(
        'Rejected${group.decisionComment.isEmpty ? '' : ': ${group.decisionComment}'} — correct it and save; it goes back to Draft for resubmission.',
      );
    }
    if (group.poNumberFromAi && group.canEditCore) {
      lines.add(
        'PO number was read from the PO file by Auto Extract and can\'t be edited — '
        'to use a different number, delete this card and add the PO manually.',
      );
    }
    if (lines.isEmpty && group.sourceFileUrl.isEmpty) return null;
    final style = AppTextStyles.subText.copyWith(fontSize: _isLaptop ? 10 : 12);
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final l in lines)
          Text(l, style: style.copyWith(color: const Color(0xFF505050))),
        // A PO filled by Auto Extract just shows "AI Created" on its card.
        if (group.sourceFileUrl.isNotEmpty) AiCreatedBadge(compact: _isLaptop),
        // if (group.sourceFileUrl.isNotEmpty)
        //   InkWell(
        //     onTap: () => showAttachmentViewer(
        //       context,
        //       url: group.sourceFileUrl,
        //       title: group.sourceFileName.isEmpty
        //           ? 'AI Extract source'
        //           : group.sourceFileName,
        //     ),
        //     child: Row(
        //       mainAxisSize: MainAxisSize.min,
        //       children: [
        //         Icon(
        //           Icons.auto_awesome,
        //           size: _isLaptop ? 12 : 14,
        //           color: AppColors.primary,
        //         ),
        //         const SizedBox(width: 4),
        //         Text(
        //           'AI Extract source: ${group.sourceFileName.isEmpty ? 'PO file' : group.sourceFileName}',
        //           style: style.copyWith(
        //             color: AppColors.primary,
        //             decoration: TextDecoration.underline,
        //           ),
        //         ),
        //       ],
        //     ),
        //   ),
      ],
    );
  }

  Widget _groupFieldRow(int groupIndex) {
    final group = _groups[groupIndex];

    const fieldBg = AppColors.inputSectionBg;
    const fieldBorder = AppColors.inputFieldBorder;

    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;

    // ============================
    // LAPTOP ONLY STYLES
    // Desktop remains unchanged.
    // ============================
    final laptopLabelStyle = AppTextStyles.fieldLabel.copyWith(
      fontSize: 10.0,
      fontWeight: FontWeight.w500,
    );

    final laptopInputStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 10.0,
      fontWeight: FontWeight.w400,
    );

    final laptopHintStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: 10.0,
      fontWeight: FontWeight.w400,
      color: const Color(0xFF9F9F9F),
    );

    final fields = <Widget>[
      // ============================
      // PO NUMBER
      // ============================
      isLaptop
          ? LabeledTextField(
              label: 'PO Number',
              hintText: 'Enter a po number',
              controller: group.poNumber,
              readOnly: !group.canEditPoNumber,
              suffix: group.poNumberFromAi ? _aiPoNumberBadge() : null,
              height: 34.0,
              labelStyle: laptopLabelStyle,
              labelGap: 5.0,
              textStyle: laptopInputStyle,
              hintStyle: laptopHintStyle,
              backgroundColor: fieldBg,
              borderColor: fieldBorder,
              isRequired: true,
              errorText: group.errors['poNumber'],
            )
          : LabeledTextField(
              // DESKTOP ORIGINAL
              label: 'PO Number',
              hintText: 'Enter a po number',
              controller: group.poNumber,
              readOnly: !group.canEditPoNumber,
              suffix: group.poNumberFromAi ? _aiPoNumberBadge() : null,
              hintStyle: _hintStyle,
              backgroundColor: fieldBg,
              borderColor: fieldBorder,
              isRequired: true,
              errorText: group.errors['poNumber'],
            ),

      // ============================
      // PO FOB — this PO's own price per piece
      // ============================
      LabeledTextField(
        label: 'PO FOB (\$)',
        hintText: '0.00',
        controller: group.poFob,
        readOnly: !group.canEditCore,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,4}')),
        ],
        onChanged: (_) => setState(() {}),
        height: isLaptop ? 34.0 : 50.0,
        labelStyle: isLaptop ? laptopLabelStyle : null,
        labelGap: isLaptop ? 5.0 : 8.0,
        textStyle: isLaptop ? laptopInputStyle : null,
        hintStyle: isLaptop ? laptopHintStyle : _hintStyle,
        backgroundColor: fieldBg,
        borderColor: fieldBorder,
        errorText: group.errors['poFob'],
      ),

      // ============================
      // PO VALUE = PO qty × PO FOB (display only)
      // ============================
      ValueListenableBuilder<int>(
        valueListenable: _qtyTick,
        builder: (_, _, _) {
          final fob = double.tryParse(group.poFob.text.trim()) ?? 0;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'PO Value',
                style: isLaptop ? laptopLabelStyle : AppTextStyles.fieldLabel,
              ),
              SizedBox(height: isLaptop ? 5.0 : 8.0),
              Container(
                height: isLaptop ? 34.0 : 50.0,
                width: double.infinity,
                alignment: Alignment.centerLeft,
                padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE9F3FF),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFC0DCFF)),
                ),
                child: Text(
                  fob == 0 ? '—' : poMoney(_poValueOf(group)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (isLaptop
                              ? laptopInputStyle
                              : AppTextStyles.dropdownLabel)
                          .copyWith(
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF004BC4),
                          ),
                ),
              ),
            ],
          );
        },
      ),

      // ============================
      // DESTINATION
      // Desktop original for now
      // ============================
      IgnorePointer(
        ignoring: group.isLocked,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _LabeledFilterDropdown(
              label: 'Destination',
              hintText: _effectiveDestinations.isEmpty
                  ? 'No shipping destinations set for this buyer'
                  : 'Select your destination',
              value: group.destination.text.isEmpty
                  ? null
                  : group.destination.text,
              options: _destinationOptions(group.destination.text),
              onChanged: (v) {
                setState(() {
                  group.destination.text = v;
                });
              },
              backgroundColor: fieldBg,
              borderColor: fieldBorder,
              hintStyle: _hintStyle,
              isRequired: true,
              errorText: group.errors['destination'],
            ),
            _destinationNote(group.destination.text),
          ],
        ),
      ),

      // The ship date comes first and gates the PCD date: production has to be
      // finished by the shipment, so the PCD calendar stays locked until a ship
      // date is picked and then only opens up to that day. Moving the ship date
      // earlier drops a PCD date that would now fall after it.
      LabeledDateField(
        label: 'Ship Date',
        hintText: 'DD/MM/YY',
        value: group.shipDate,
        enabled: !group.isLocked,
        onDisabledTap: () => _toast(_lockedMessage(group)),
        onChanged: (d) {
          final pcd = group.pcdDate;
          final clearedPcd =
              pcd != null &&
              DateUtils.dateOnly(pcd).isAfter(DateUtils.dateOnly(d));
          setState(() {
            group.shipDate = d;
            if (clearedPcd) {
              group.pcdDate = null;
            }
          });
          if (clearedPcd) {
            showMessagePopup(
              context,
              title: 'PCD Date Cleared',
              message:
                  'The PCD date was after the new ship date, so it has been '
                  'cleared. Please select it again.',
            );
          }
        },
        hintStyle: _hintStyle,
        calendarIconSize: isLaptop ? 14 : 20,
        backgroundColor: fieldBg,
        borderColor: fieldBorder,
        isRequired: true,
        errorText: group.errors['shipDate'],
      ),

      LabeledDateField(
        label: 'PCD Date',
        hintText: 'DD/MM/YY',
        value: group.pcdDate,
        onChanged: (d) {
          setState(() {
            group.pcdDate = d;
          });
        },
        enabled: group.shipDate != null && !group.isLocked,
        maxDate: group.shipDate,
        onDisabledTap: group.isLocked
            ? () => _toast(_lockedMessage(group))
            : () => showMessagePopup(
                context,
                title: 'Ship Date Required',
                message: 'Please select the ship date before the PCD date.',
              ),
        hintStyle: _hintStyle,
        calendarIconSize: isLaptop ? 14 : 20,
        backgroundColor: fieldBg,
        borderColor: fieldBorder,
        isRequired: true,
        errorText: group.errors['pcdDate'],
      ),
      // ============================
      // PO SHEET
      // ============================
      LabeledUploadField(
        label: 'PO Sheet',
        fileName: group.poSheetUploading
            ? 'Uploading...'
            : group.poSheetFileName,
        fileSizeLabel: group.poSheetFileSizeLabel,
        onTap: () => group.isLocked
            ? _toast(_lockedMessage(group))
            : _pickPoFile(
                onUploading: (v) {
                  setState(() {
                    group.poSheetUploading = v;
                  });
                },
                onPicked: (result) {
                  setState(() {
                    group.poSheetFileName = result.fileName;
                    group.poSheetFileSizeLabel = result.sizeLabel;
                    group.poSheetUrl = result.url;
                  });
                },
              ),
        // View only — attachments have no download action.
        onView: group.poSheetUrl == null
            ? null
            : () => showAttachmentViewer(
                context,
                url: group.poSheetUrl!,
                title: 'PO Sheet',
              ),
        onRemove:
            group.isLocked ||
                group.poSheetFileName == null ||
                group.poSheetUploading
            ? null
            : () => _confirmRemovePoFile(
                label: 'PO Sheet',
                clear: () {
                  group.poSheetFileName = null;
                  group.poSheetFileSizeLabel = null;
                  group.poSheetUrl = null;
                },
              ),
        isRequired: true,
        errorText: group.errors['poSheet'],
      ),

      // ============================
      // SALES CONTRACT NUMBER
      // ============================
      isLaptop
          ? LabeledTextField(
              label: 'Sales Contract Number',
              hintText: 'Enter sales contract number',
              controller: group.salesContractNumber,
              height: 34.0,
              labelStyle: laptopLabelStyle,
              labelGap: 5.0,
              textStyle: laptopInputStyle,
              hintStyle: laptopHintStyle,
              backgroundColor: fieldBg,
              borderColor: fieldBorder,
              isRequired: true,
              errorText: group.errors['salesContractNumber'],
            )
          : LabeledTextField(
              // DESKTOP ORIGINAL
              label: 'Sales Contract Number',
              hintText: 'Enter sales contract number',
              controller: group.salesContractNumber,
              hintStyle: _hintStyle,
              backgroundColor: fieldBg,
              borderColor: fieldBorder,
              isRequired: true,
              errorText: group.errors['salesContractNumber'],
            ),

      // ============================
      // SALES CONTRACT
      // ============================
      LabeledUploadField(
        label: 'Sales Contract',
        fileName: group.salesContractUploading
            ? 'Uploading...'
            : group.salesContractFileName,
        fileSizeLabel: group.salesContractFileSizeLabel,
        onTap: () => group.isLocked
            ? _toast(_lockedMessage(group))
            : _pickPoFile(
                onUploading: (v) {
                  setState(() {
                    group.salesContractUploading = v;
                  });
                },
                onPicked: (result) {
                  setState(() {
                    group.salesContractFileName = result.fileName;
                    group.salesContractFileSizeLabel = result.sizeLabel;
                    group.salesContractUrl = result.url;
                  });
                },
              ),
        onView: group.salesContractUrl == null
            ? null
            : () => showAttachmentViewer(
                context,
                url: group.salesContractUrl!,
                title: 'Sales Contract',
              ),
        onRemove:
            group.isLocked ||
                group.salesContractFileName == null ||
                group.salesContractUploading
            ? null
            : () => _confirmRemovePoFile(
                label: 'Sales Contract',
                clear: () {
                  group.salesContractFileName = null;
                  group.salesContractFileSizeLabel = null;
                  group.salesContractUrl = null;
                },
              ),
        isRequired: true,
        errorText: group.errors['salesContract'],
      ),
    ];

    // ==========================================
    // ORIGINAL DESKTOP WIDTHS - DO NOT CHANGE
    // ==========================================
    final desktopWidths = <double>[
      _fieldNumberW,
      110, // PO FOB
      130, // PO Value
      _fieldDestinationW,
      _fieldDateW,
      _fieldDateW,
      _fieldUploadW,
      _fieldContractNumberW,
      _fieldUploadW,
    ];

    // ==========================================
    // LAPTOP WIDTHS ONLY
    // ==========================================
    final laptopWidths = <double>[150, 90, 110, 150, 115, 115, 165, 160, 165];

    // First line: PO Number, Destination, Ship Date, PCD Date, PO Sheet,
    // Sales Contract Number, Sales Contract. Second line: PO FOB, PO Value.
    const firstLine = [0, 3, 4, 5, 6, 7, 8];
    const secondLine = [1, 2];

    return LayoutBuilder(
      builder: (context, constraints) {
        final widths = isLaptop ? laptopWidths : desktopWidths;

        Widget line(List<int> idx) {
          final totalMinWidth =
              idx.map((i) => widths[i]).reduce((a, b) => a + b) +
              _fieldGap * (idx.length - 1);

          // If available width becomes smaller,
          // wrap fields instead of overflowing.
          if (constraints.maxWidth < totalMinWidth) {
            return Wrap(
              spacing: _fieldGap,
              runSpacing: _fieldGap,
              crossAxisAlignment: WrapCrossAlignment.start,
              children: [
                for (final i in idx)
                  SizedBox(width: widths[i], child: fields[i]),
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var k = 0; k < idx.length; k++) ...[
                SizedBox(width: widths[idx[k]], child: fields[idx[k]]),
                if (k != idx.length - 1) SizedBox(width: _fieldGap),
              ],
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(firstLine),
            SizedBox(height: _fieldGap),
            line(secondLine),
          ],
        );
      },
    );
  }

  Widget _buildGroupCard(int groupIndex) {
    final group = _groups[groupIndex];
    final sizes = _sizesFor(group);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _groupFieldRow(groupIndex),
        SizedBox(height: _innerGap),
        // The qty breakdown is read-only once the PO is approved (or waiting
        // for Audit): qty changes go through an edit request.
        IgnorePointer(
          ignoring: !group.canEditCore,
          child: Opacity(
            opacity: group.canEditCore ? 1 : 0.75,
            child: Container(
              padding: EdgeInsets.all(_tableWrapperPad),
              decoration: BoxDecoration(
                color: AppColors.pageBackground,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(8),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final minWidth = _miniTableWidth(group);

                    final fitsFlex = constraints.maxWidth >= minWidth;

                    Widget pane(_PoPane p, bool paneFitsFlex) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _miniHeader(group, paneFitsFlex, p),
                          _miniBody(groupIndex, paneFitsFlex, p),
                          _miniTotalRow(groupIndex, paneFitsFlex, p),
                        ],
                      );
                    }

                    if (fitsFlex) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: (_slW + _colorW).round(),
                            child: pane(_PoPane.left, true),
                          ),
                          // No size columns at all with "Add size later".
                          if (sizes.isNotEmpty)
                            Expanded(
                              flex: (sizes.length * _sizeW).round(),
                              child: pane(_PoPane.sizes, true),
                            ),
                          Expanded(
                            flex: (_orderQtyW + _actionW).round(),
                            child: pane(_PoPane.right, true),
                          ),
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: _slW + _colorW,
                          child: pane(_PoPane.left, false),
                        ),
                        if (sizes.isEmpty) const Spacer(),
                        if (sizes.isNotEmpty)
                          Expanded(
                            child: Scrollbar(
                              controller: _sizeScrollControllerFor(groupIndex),
                              thumbVisibility: true,
                              child: SingleChildScrollView(
                                controller: _sizeScrollControllerFor(
                                  groupIndex,
                                ),
                                scrollDirection: Axis.horizontal,
                                child: SizedBox(
                                  width: sizes.length * _sizeW,
                                  child: pane(_PoPane.sizes, false),
                                ),
                              ),
                            ),
                          ),
                        SizedBox(
                          width: _orderQtyW + _actionW,
                          child: pane(_PoPane.right, false),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        for (final key in const ['colour', 'breakdown'])
          if (group.errors[key] != null) ...[
            const SizedBox(height: 4),
            Text(
              group.errors[key]!,
              style: const TextStyle(color: Colors.red, fontSize: 11),
            ),
          ],
      ],
    );
  }

  Widget _miniColumnSlot(double width, bool fitsFlex, Widget child) {
    return fitsFlex
        ? Expanded(flex: width.round(), child: child)
        : SizedBox(width: width, child: child);
  }

  Widget _miniHeaderCell({
    required double width,
    required String label,
    required bool fitsFlex,
    TextStyle? textStyle,
    bool showLeftBorder = true,
    Alignment alignment = Alignment.center,
  }) {
    return _miniColumnSlot(
      width,
      fitsFlex,
      Container(
        height: _miniHeaderH,
        padding: EdgeInsets.symmetric(horizontal: _cellPadH),
        alignment: alignment,
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(
            left: showLeftBorder
                ? const BorderSide(color: AppColors.border)
                : BorderSide.none,
          ),
        ),
        child: SelectableOverflowText(
          label,
          style:
              textStyle ??
              AppTextStyles.tableHeader.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: _headerFont,
              ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  Widget _miniHeader(PoGroup group, bool fitsFlex, _PoPane pane) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (pane == _PoPane.left) ...[
            _miniHeaderCell(
              width: _slW,
              label: 'SL',
              fitsFlex: fitsFlex,
              showLeftBorder: false,
            ),
            _miniHeaderCell(width: _colorW, label: 'Color', fitsFlex: fitsFlex),
          ],
          if (pane == _PoPane.sizes)
            for (final size in _sizesFor(group))
              _miniHeaderCell(width: _sizeW, label: size, fitsFlex: fitsFlex),
          if (pane == _PoPane.right) ...[
            _miniHeaderCell(
              width: _orderQtyW,
              label: 'Order Qty',
              fitsFlex: fitsFlex,
            ),
            _miniHeaderCell(
              width: _actionW,
              label: 'Action',
              fitsFlex: fitsFlex,
            ),
          ],
        ],
      ),
    );
  }

  Widget _stackedColumn({
    required double width,
    required bool fitsFlex,
    required List<Widget> children,
    AlignmentGeometry alignment = Alignment.centerLeft,
    bool showLeftBorder = true,
  }) {
    return _miniColumnSlot(
      width,
      fitsFlex,
      Container(
        decoration: BoxDecoration(
          border: Border(
            left: showLeftBorder
                ? const BorderSide(color: AppColors.border)
                : BorderSide.none,
          ),
        ),
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++)
              Container(
                height: _rowH,
                padding: EdgeInsets.symmetric(horizontal: _cellPadH),
                alignment: alignment,
                decoration: BoxDecoration(
                  border: Border(
                    bottom: i == children.length - 1
                        ? BorderSide.none
                        : const BorderSide(color: AppColors.border),
                  ),
                ),
                child: children[i],
              ),
          ],
        ),
      ),
    );
  }

  Widget _plainInput(
    TextEditingController controller,
    String hint, {
    TextAlign textAlign = TextAlign.start,
    ValueChanged<String>? onChanged,
    bool numericOnly = false,
    FocusNode? focusNode,
  }) {
    return TextField(
      controller: controller,
      focusNode: focusNode,
      textAlign: textAlign,
      keyboardType: numericOnly ? TextInputType.number : null,
      inputFormatters: numericOnly
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      style: AppTextStyles.tableData.copyWith(
        fontWeight: FontWeight.w400,
        fontSize: _bodyFont,
      ),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: _hintStyle,
        border: InputBorder.none,
        contentPadding: EdgeInsets.zero,
      ),
      onChanged: onChanged,
    );
  }

  /// Arrow-key navigation across the editable cells of a PO card: up/down
  /// walk the color rows, left/right walk the columns, which are the sizes
  /// followed by Order Qty. Left/right only leave a cell once the caret sits
  /// at that edge of the value, so they still move inside the digits being
  /// typed. Order Qty is skipped while it shows the read-only size total.
  KeyEventResult _handlePoCellKey(
    KeyEvent event,
    PoGroup group,
    int rowIndex,
    int colIndex,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final sizes = _sizesFor(group);
    final controller = _poCellController(
      group.colorRows[rowIndex],
      colIndex,
      sizes,
    );
    if (controller == null) return KeyEventResult.ignored;
    final selection = controller.selection;

    var nextRow = rowIndex;
    var nextCol = colIndex;

    if (key == LogicalKeyboardKey.arrowUp) {
      nextRow -= 1;
    } else if (key == LogicalKeyboardKey.arrowDown) {
      nextRow += 1;
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      if (!selection.isCollapsed || selection.baseOffset > 0) {
        return KeyEventResult.ignored;
      }
      nextCol -= 1;
    } else if (key == LogicalKeyboardKey.arrowRight) {
      if (!selection.isCollapsed ||
          selection.baseOffset < controller.text.length) {
        return KeyEventResult.ignored;
      }
      nextCol += 1;
    } else {
      return KeyEventResult.ignored;
    }

    if (nextRow < 0 || nextRow >= group.colorRows.length) {
      return KeyEventResult.ignored;
    }
    if (nextCol < 0 || nextCol > sizes.length) {
      return KeyEventResult.ignored;
    }

    final targetRow = group.colorRows[nextRow];
    final targetNode = _poCellFocus(targetRow, nextCol, sizes);
    final targetController = _poCellController(targetRow, nextCol, sizes);
    if (targetNode == null || targetController == null) {
      return KeyEventResult.ignored;
    }

    targetNode.requestFocus();
    targetController.selection = TextSelection.collapsed(
      offset: targetController.text.length,
    );
    return KeyEventResult.handled;
  }

  /// [colIndex] below [sizes].length (the card's size columns, see
  /// [_sizesFor]) is that size's cell; the one past the end is Order Qty.
  TextEditingController? _poCellController(
    PoColorRow row,
    int colIndex,
    List<String> sizes,
  ) {
    if (colIndex == sizes.length) {
      return row.orderQty;
    }
    return row.sizeQty[sizes[colIndex]];
  }

  FocusNode? _poCellFocus(PoColorRow row, int colIndex, List<String> sizes) {
    if (colIndex == sizes.length) {
      return row.orderQtyFocus;
    }
    return row.sizeFocus[sizes[colIndex]];
  }

  int _sizeTotal(PoGroup group, String size) {
    return group.colorRows.fold(
      0,
      (sum, row) => sum + (int.tryParse(row.sizeQty[size]?.text ?? '') ?? 0),
    );
  }

  int _rowSizeTotal(PoColorRow row) {
    return row.sizeQty.values.fold(
      0,
      (sum, controller) => sum + (int.tryParse(controller.text) ?? 0),
    );
  }

  bool _hasSizeQty(PoColorRow row) => row.sizeQty.values.any(
    (controller) => (int.tryParse(controller.text.trim()) ?? 0) > 0,
  );

  /// Order Qty starts as the sum of the size cells and can be overridden.
  /// The reset action restores automatic totals for the row.
  Widget _orderQtyCell(PoGroup group, int rowIndex) {
    final row = group.colorRows[rowIndex];
    row.hadSizeQty = _hasSizeQty(row);

    return Row(
      children: [
        Expanded(
          child: Focus(
            onKeyEvent: (_, event) => _handlePoCellKey(
              event,
              group,
              rowIndex,
              _sizesFor(group).length,
            ),
            child: _plainInput(
              row.orderQty,
              'Enter qty',
              textAlign: TextAlign.center,
              numericOnly: true,
              focusNode: row.orderQtyFocus,
              onChanged: (_) => _qtyChanged(row, orderQtyEdited: true),
            ),
          ),
        ),
        if (row.manualOrderQty && _sizesFor(group).isNotEmpty)
          Tooltip(
            message: 'Use size total',
            child: IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 24, height: 32),
              icon: const Icon(Icons.sync, size: 16),
              onPressed: () {
                row.manualOrderQty = false;
                row.orderQty.text = '${_rowSizeTotal(row)}';
                setState(() {});
              },
            ),
          ),
      ],
    );
  }

  int _orderQtyTotal(PoGroup group) {
    return group.colorRows.fold(
      0,
      (sum, row) => sum + (int.tryParse(row.orderQty.text) ?? 0),
    );
  }

  List<String> get _effectiveColours => widget.colours.isNotEmpty
      ? widget.colours
      : (widget.useMockColours ? mockPoColors : const <String>[]);

  Widget _colorCell(PoGroup group, PoColorRow row) {
    final taken = {
      for (final other in group.colorRows)
        if (!identical(other, row) && other.color != null) other.color!,
    };

    final field = TableSelectField(
      hintText: 'Select a color name',
      value: row.color,
      options: [
        for (final colour in _effectiveColours)
          // A row's own colour stays offered even when another row (a
          // second item in the same colour, from Auto Extract) also uses it.
          if (!taken.contains(colour) || colour == row.color) colour,
      ],
      hintStyle: _hintStyle,
      onSelected: (value) {
        setState(() {
          row.color = value;
          if (group.colorRows.every((r) => (r.color ?? '').trim().isNotEmpty)) {
            group.errors.remove('colour');
          }
        });
      },
    );
    // Rows from a PO sheet name their item, which tells apart two rows of
    // the same colour.
    if (row.item.isEmpty) return field;
    return Tooltip(message: 'Item: ${row.item}', child: field);
  }

  Widget _miniBody(int groupIndex, bool fitsFlex, _PoPane pane) {
    final group = _groups[groupIndex];
    final sizes = _sizesFor(group);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pane == _PoPane.left) ...[
          _stackedColumn(
            width: _slW,
            fitsFlex: fitsFlex,
            alignment: Alignment.center,
            showLeftBorder: false,
            children: [
              for (var i = 0; i < group.colorRows.length; i++)
                SelectableOverflowText(
                  '${i + 1}',
                  style: AppTextStyles.tableData.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: _bodyFont,
                  ),
                ),
            ],
          ),
          _stackedColumn(
            width: _colorW,
            fitsFlex: fitsFlex,
            children: [
              for (final row in group.colorRows) _colorCell(group, row),
            ],
          ),
        ],
        if (pane == _PoPane.sizes)
          for (var sizeIndex = 0; sizeIndex < sizes.length; sizeIndex++)
            _stackedColumn(
              width: _sizeW,
              fitsFlex: fitsFlex,
              alignment: Alignment.center,
              children: [
                for (
                  var rowIndex = 0;
                  rowIndex < group.colorRows.length;
                  rowIndex++
                )
                  Focus(
                    onKeyEvent: (_, event) =>
                        _handlePoCellKey(event, group, rowIndex, sizeIndex),
                    child: _plainInput(
                      group.colorRows[rowIndex].sizeQty[sizes[sizeIndex]]!,
                      'Enter ${sizes[sizeIndex]}',
                      textAlign: TextAlign.center,
                      numericOnly: true,
                      focusNode:
                          group.colorRows[rowIndex].sizeFocus[sizes[sizeIndex]],
                      onChanged: (_) => _qtyChanged(group.colorRows[rowIndex]),
                    ),
                  ),
              ],
            ),
        if (pane == _PoPane.right) ...[
          _stackedColumn(
            width: _orderQtyW,
            fitsFlex: fitsFlex,
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < group.colorRows.length; i++)
                _orderQtyCell(group, i),
            ],
          ),
          _stackedColumn(
            width: _actionW,
            fitsFlex: fitsFlex,
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < group.colorRows.length; i++)
                _rowActionIcons(groupIndex, i),
            ],
          ),
        ],
      ],
    );
  }

  Widget _miniTotalRow(int groupIndex, bool fitsFlex, _PoPane pane) {
    final group = _groups[groupIndex];

    Widget slot(double width, Widget child) {
      return _miniColumnSlot(width, fitsFlex, child);
    }

    Widget totalText(String value) {
      return Center(
        child: SelectableOverflowText(
          value,
          style: TextStyle(
            fontSize: _headerFont,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      );
    }

    return Container(
      height: _rowH,
      decoration: const BoxDecoration(
        color: Color(0xFFF9F9F9),
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: ValueListenableBuilder<int>(
        valueListenable: _qtyTick,
        builder: (_, _, _) => Row(
          children: [
            if (pane == _PoPane.left) ...[
              slot(_slW, const SizedBox.shrink()),
              slot(
                _colorW,
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: _cellPadH),
                  child: Center(
                    child: SelectableOverflowText(
                      'Total',
                      style: AppTextStyles.tableHeader.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                        fontSize: _headerFont,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            if (pane == _PoPane.sizes)
              for (final size in _sizesFor(group))
                slot(_sizeW, totalText('${_sizeTotal(group, size)}')),
            if (pane == _PoPane.right) ...[
              slot(_orderQtyW, totalText('${_orderQtyTotal(group)}')),
              slot(_actionW, const SizedBox.shrink()),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionIcon({required Widget icon, required VoidCallback onTap}) {
    final size = _actionSlotSize;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        width: size,
        height: size,
        child: Center(child: icon),
      ),
    );
  }

  Widget _rowActionIcons(int groupIndex, int rowIndex) {
    final slotSize = _actionSlotSize;
    final gap = _actionGap;
    final iconSize = _actionIconSize;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rowIndex == 0) ...[
          SizedBox(width: slotSize, height: slotSize),
          SizedBox(width: gap),
          Tooltip(
            message: 'Add color row',
            child: SmallAddCircleButton(
              size: _smallAddCircle,
              onTap: () => _addColorRow(groupIndex),
            ),
          ),
        ] else ...[
          Tooltip(
            message: 'Add color row',
            child: SmallAddCircleButton(
              size: _smallAddCircle,
              onTap: () => _addColorRow(groupIndex),
            ),
          ),
          SizedBox(width: gap),
          _actionIcon(
            icon: Image.asset(
              'assets/icons/delete.png',
              width: iconSize,
              height: iconSize,
            ),
            onTap: () => _deleteColorRow(groupIndex, rowIndex),
          ),
        ],
        SizedBox(width: gap),
        _actionIcon(
          icon: Icon(
            Icons.copy_outlined,
            size: iconSize,
            color: AppColors.textPrimary,
          ),
          onTap: () => _duplicateColorRow(groupIndex, rowIndex),
        ),
      ],
    );
  }
}

class _LabeledFilterDropdown extends StatelessWidget {
  final String label;
  final String hintText;
  final String? value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final Color? backgroundColor;
  final Color? borderColor;
  final TextStyle? hintStyle;
  final bool isRequired;
  final String? errorText;

  /// False shows the field greyed out with a lock icon and [disabledNote]
  /// under it, and it doesn't open.
  final bool enabled;
  final String? disabledNote;

  const _LabeledFilterDropdown({
    required this.label,
    required this.hintText,
    required this.value,
    required this.options,
    required this.onChanged,
    this.backgroundColor,
    this.borderColor,
    this.hintStyle,
    this.isRequired = false,
    this.errorText,
    this.enabled = true,
    this.disabledNote,
  });

  @override
  Widget build(BuildContext context) {
    final bool isLaptop =
        Responsive.getDeviceType(context) == DeviceType.laptop;

    // Laptop: Label = 12 / w500
    // Desktop: original
    final labelStyle = isLaptop
        ? AppTextStyles.fieldLabel.copyWith(
            fontSize: 12.0,
            fontWeight: FontWeight.w500,
          )
        : AppTextStyles.fieldLabel;

    // Laptop: Selected value = 11 / w400
    // Desktop: original
    final valueStyle = isLaptop
        ? AppTextStyles.dropdownLabel.copyWith(
            fontSize: 11.0,
            fontWeight: FontWeight.w400,
            color: AppColors.textPrimary,
          )
        : null;

    // Laptop: Hint = 10 / w400
    // Desktop: original
    final effectiveHintStyle = isLaptop
        ? (hintStyle ?? AppTextStyles.dropdownLabel).copyWith(
            fontSize: 10.0,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF9F9F9F),
          )
        : hintStyle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          // Desktop = original 8
          padding: EdgeInsets.only(bottom: isLaptop ? 5.0 : 8.0),
          child: Row(
            children: [
              Flexible(child: SelectableOverflowText(label, style: labelStyle)),
              if (isRequired)
                Text(' *', style: labelStyle.copyWith(color: Colors.red)),
            ],
          ),
        ),

        // Plain click opens the menu: no click-to-copy on the label (its
        // text-selection handling swallowed clicks with a slight drag), and
        // the searchable menu, which builds only the visible rows and has a
        // search box — a long destination list no longer freezes it.
        IgnorePointer(
          ignoring: !enabled,
          child: Opacity(
            opacity: enabled ? 1 : 0.6,
            child: FilterDropdownWidget(
              label: value ?? hintText,
              options: options,
              searchable: true,
              onSelected: onChanged,
              width: double.infinity,

              height: isLaptop ? 34.0 : 50.0,

              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 10, vertical: 4)
                  : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),

              backgroundColor: enabled
                  ? (backgroundColor ?? AppColors.dropdownBg)
                  : const Color(0xFFEDEDED),

              borderColor: errorText != null
                  ? Colors.red
                  : (borderColor ?? AppColors.dropdownBorder),

              labelStyle: value == null ? effectiveHintStyle : valueStyle,
              trailing: enabled
                  ? null
                  : Icon(
                      Icons.lock_outline,
                      size: isLaptop ? 12 : 14,
                      color: AppColors.textSecondary,
                    ),
            ),
          ),
        ),
        if (!enabled && disabledNote != null) ...[
          SizedBox(height: isLaptop ? 3 : 4),
          Text(
            disabledNote!,
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: isLaptop ? 10 : 11,
            ),
          ),
        ],

        if (errorText != null) ...[
          SizedBox(height: isLaptop ? 3 : 4),
          Text(
            errorText!,
            style: TextStyle(color: Colors.red, fontSize: isLaptop ? 10 : 11),
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// TNA DETAILS TABLE (unchanged)
// ═══════════════════════════════════════════════════════════════════
class _DetailsColumnSpec {
  final String label;
  final double width;
  final bool hasFilter;
  final String Function(TnaDetailsItem item)? valueOf;

  const _DetailsColumnSpec(
    this.label,
    this.width, {
    this.hasFilter = true,
    this.valueOf,
  });
}

String _detailsValueName(TnaDetailsItem i) => i.name;
String _detailsValueUnit(TnaDetailsItem i) => i.unit;
String _detailsValuePlannedDate(TnaDetailsItem i) => i.plannedDate;
String _detailsValueActualDate(TnaDetailsItem i) => i.actualDate;
String _detailsValueRequiredQty(TnaDetailsItem i) => i.requiredQty;
String _detailsValuePendingQty(TnaDetailsItem i) => i.pendingQty;
String _detailsValueStatus(TnaDetailsItem i) => i.status?.label ?? '-';
String _detailsValueTimelineStatus(TnaDetailsItem i) =>
    i.timelineStatus?.label ?? '-';
String _detailsValueRisk(TnaDetailsItem i) => i.risk?.label ?? '-';

// ── Desktop / tablet / mobile widths (unchanged) ───────────────────
const double _detailsGroupColW = 48;
const double _detailsIndexColW = 48;
const double _detailsItemColW = 320;
const double _detailsUmColW = 80;
const double _detailsDateColW = 130;
const double _detailsQtyColW = 120;
const double _detailsStatusColW = 130;
const double _detailsTimelineColW = 150;
const double _detailsStatusBadgeW = 120;
const double _detailsTimelineBadgeW = 70;
const double _detailsBadgeH = 22;
const double _detailsRiskColW = 80;
const double _detailsRowHeight = 44;
const double _detailsHeaderHeight = 48;

// ── Laptop (1024-1440) widths — smaller so the whole table fits ─────
const double _detailsGroupColWLaptop = 34;
const double _detailsIndexColWLaptop = 34;
const double _detailsItemColWLaptop = 180;
const double _detailsUmColWLaptop = 55;
const double _detailsDateColWLaptop = 88;
const double _detailsQtyColWLaptop = 82;
const double _detailsStatusColWLaptop = 95;
const double _detailsTimelineColWLaptop = 105;
const double _detailsStatusBadgeWLaptop = 88;
const double _detailsTimelineBadgeWLaptop = 80;
const double _detailsBadgeHLaptop = 20;
const double _detailsRiskColWLaptop = 60;
const double _detailsRowHeightLaptop = 40;
const double _detailsHeaderHeightLaptop = 38;

const List<_DetailsColumnSpec> _detailsColumns = [
  _DetailsColumnSpec('SL', _detailsIndexColW, hasFilter: false),
  _DetailsColumnSpec('Items', _detailsItemColW, valueOf: _detailsValueName),
  _DetailsColumnSpec('UM', _detailsUmColW, valueOf: _detailsValueUnit),
  _DetailsColumnSpec(
    'Planned Date',
    _detailsDateColW,
    valueOf: _detailsValuePlannedDate,
  ),
  _DetailsColumnSpec(
    'Actual Date',
    _detailsDateColW,
    valueOf: _detailsValueActualDate,
  ),
  _DetailsColumnSpec(
    'Required Qty',
    _detailsQtyColW,
    valueOf: _detailsValueRequiredQty,
  ),
  _DetailsColumnSpec(
    'Pending Qty',
    _detailsQtyColW,
    valueOf: _detailsValuePendingQty,
  ),
  _DetailsColumnSpec(
    'Status',
    _detailsStatusColW,
    valueOf: _detailsValueStatus,
  ),
  _DetailsColumnSpec(
    'Timeline Status',
    _detailsTimelineColW,
    valueOf: _detailsValueTimelineStatus,
  ),
  _DetailsColumnSpec('Risk', _detailsRiskColW, valueOf: _detailsValueRisk),
];

List<String> _detailsDistinctValues(
  _DetailsColumnSpec column,
  List<TnaDetailsItem> items,
) {
  final valueOf = column.valueOf;
  if (valueOf == null) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final item in items) {
    if (seen.add(valueOf(item))) result.add(valueOf(item));
  }
  return result;
}

class TnaDetailsTableWidget extends StatefulWidget {
  final List<TnaDetailsGroup> groups;

  const TnaDetailsTableWidget({super.key, required this.groups});

  @override
  State<TnaDetailsTableWidget> createState() => _TnaDetailsTableWidgetState();
}

class _TnaDetailsTableWidgetState extends State<TnaDetailsTableWidget> {
  final Map<int, Set<String>> _activeFilters = {};
  int? _sortColumnIndex;
  bool _sortAscending = true;
  final ScrollController _horizontalScrollController = ScrollController();

  List<TnaDetailsItem> get _allItems => [
    for (final g in widget.groups) ...g.items,
  ];

  @override
  void dispose() {
    _horizontalScrollController.dispose();
    super.dispose();
  }

  // ── Resolved (laptop-aware) layout values for this build ───────────
  bool _isLaptop(BuildContext context) =>
      Responsive.getDeviceType(context) == DeviceType.laptop;

  double _groupColW(bool isLaptop) =>
      isLaptop ? _detailsGroupColWLaptop : _detailsGroupColW;
  double _indexColW(bool isLaptop) =>
      isLaptop ? _detailsIndexColWLaptop : _detailsIndexColW;
  double _itemColW(bool isLaptop) =>
      isLaptop ? _detailsItemColWLaptop : _detailsItemColW;
  double _umColW(bool isLaptop) =>
      isLaptop ? _detailsUmColWLaptop : _detailsUmColW;
  double _dateColW(bool isLaptop) =>
      isLaptop ? _detailsDateColWLaptop : _detailsDateColW;
  double _qtyColW(bool isLaptop) =>
      isLaptop ? _detailsQtyColWLaptop : _detailsQtyColW;
  double _statusColW(bool isLaptop) =>
      isLaptop ? _detailsStatusColWLaptop : _detailsStatusColW;
  double _timelineColW(bool isLaptop) =>
      isLaptop ? _detailsTimelineColWLaptop : _detailsTimelineColW;
  double _statusBadgeW(bool isLaptop) =>
      isLaptop ? _detailsStatusBadgeWLaptop : _detailsStatusBadgeW;
  double _timelineBadgeW(bool isLaptop) =>
      isLaptop ? _detailsTimelineBadgeWLaptop : _detailsTimelineBadgeW;
  double _badgeH(bool isLaptop) =>
      isLaptop ? _detailsBadgeHLaptop : _detailsBadgeH;
  double _riskColW(bool isLaptop) =>
      isLaptop ? _detailsRiskColWLaptop : _detailsRiskColW;
  double _rowH(bool isLaptop) =>
      isLaptop ? _detailsRowHeightLaptop : _detailsRowHeight;
  double _headerH(bool isLaptop) =>
      isLaptop ? _detailsHeaderHeightLaptop : _detailsHeaderHeight;

  /// Total table width for the current breakpoint.
  double _tableWidth(bool isLaptop) =>
      _groupColW(isLaptop) +
      _indexColW(isLaptop) +
      _itemColW(isLaptop) +
      _umColW(isLaptop) +
      (_dateColW(isLaptop) * 2) +
      (_qtyColW(isLaptop) * 2) +
      _statusColW(isLaptop) +
      _timelineColW(isLaptop) +
      _riskColW(isLaptop);

  List<TnaDetailsItem> _visibleItemsFor(TnaDetailsGroup group) {
    var items = group.items.where((item) {
      for (final entry in _activeFilters.entries) {
        final valueOf = _detailsColumns[entry.key].valueOf!;
        if (!entry.value.contains(valueOf(item))) return false;
      }
      return true;
    }).toList();

    final sortIndex = _sortColumnIndex;
    if (sortIndex != null) {
      final valueOf = _detailsColumns[sortIndex].valueOf!;
      items.sort((a, b) {
        final cmp = valueOf(
          a,
        ).toLowerCase().compareTo(valueOf(b).toLowerCase());
        return _sortAscending ? cmp : -cmp;
      });
    }
    return items;
  }

  void _applySort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
    });
  }

  void _applyFilter(int columnIndex, Set<String> values) {
    final allValues = _detailsDistinctValues(
      _detailsColumns[columnIndex],
      _allItems,
    );
    setState(() {
      if (values.length >= allValues.length) {
        _activeFilters.remove(columnIndex);
      } else {
        _activeFilters[columnIndex] = values;
      }
    });
  }

  void _clearColumn(int columnIndex) {
    setState(() {
      _activeFilters.remove(columnIndex);
      if (_sortColumnIndex == columnIndex) _sortColumnIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLaptop = _isLaptop(context);
    final tableWidth = _tableWidth(isLaptop);

    return LayoutBuilder(
      builder: (context, constraints) {
        final fitsFlex = constraints.maxWidth >= tableWidth;

        final groupWidgets = <Widget>[];
        var start = 1;
        for (final group in widget.groups) {
          final items = _visibleItemsFor(group);
          if (items.isEmpty) continue;
          groupWidgets.add(
            _buildDetailsGroup(group, items, start, fitsFlex, isLaptop),
          );
          start += items.length;
        }

        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [_buildDetailsHeader(fitsFlex, isLaptop), ...groupWidgets],
        );

        return Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: fitsFlex
              ? table
              : Scrollbar(
                  controller: _horizontalScrollController,
                  thumbVisibility: true,
                  trackVisibility: true,
                  child: SingleChildScrollView(
                    controller: _horizontalScrollController,
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(width: tableWidth, child: table),
                  ),
                ),
        );
      },
    );
  }

  Widget _detailsColumnSlot(double width, bool fitsFlex, Widget child) {
    return fitsFlex
        ? Expanded(flex: width.round(), child: child)
        : SizedBox(width: width, child: child);
  }

  Widget _detailsHeaderChrome({required Widget child, required bool isLaptop}) {
    return Container(
      height: _headerH(isLaptop),
      padding: EdgeInsets.symmetric(horizontal: isLaptop ? 4 : 8),
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: child,
    );
  }

  Widget _buildDetailsHeader(bool fitsFlex, bool isLaptop) {
    final allItems = _allItems;
    final headerFontSize = isLaptop ? 12.0 : 14.0;

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _detailsColumnSlot(
            _groupColW(isLaptop),
            fitsFlex,
            _detailsHeaderChrome(
              child: const SizedBox.shrink(),
              isLaptop: isLaptop,
            ),
          ),
          for (var i = 0; i < _detailsColumns.length; i++)
            _detailsColumnSlot(
              _columnWidthAt(i, isLaptop),
              fitsFlex,
              _detailsHeaderChrome(
                isLaptop: isLaptop,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _detailsColumns[i].label,
                        style: AppTextStyles.tableHeader.copyWith(
                          fontSize: headerFontSize,
                          fontWeight: isLaptop
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: const Color(0xFF3E3E3E),
                          height: 1.2,
                        ),
                        // SL (no filter) is centred over its centred numbers.
                        textAlign: _detailsColumns[i].hasFilter
                            ? TextAlign.start
                            : TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_detailsColumns[i].hasFilter)
                      ColumnFilterButton(
                        values: _detailsDistinctValues(
                          _detailsColumns[i],
                          allItems,
                        ),
                        selected: _activeFilters[i],
                        active:
                            _activeFilters.containsKey(i) ||
                            _sortColumnIndex == i,
                        onSort: (ascending) => _applySort(i, ascending),
                        onApply: (values) => _applyFilter(i, values),
                        onClear: () => _clearColumn(i),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  double _columnWidthAt(int index, bool isLaptop) {
    switch (index) {
      case 0:
        return _indexColW(isLaptop);
      case 1:
        return _itemColW(isLaptop);
      case 2:
        return _umColW(isLaptop);
      case 3:
      case 4:
        return _dateColW(isLaptop);
      case 5:
      case 6:
        return _qtyColW(isLaptop);
      case 7:
        return _statusColW(isLaptop);
      case 8:
        return _timelineColW(isLaptop);
      case 9:
        return _riskColW(isLaptop);
      default:
        return _itemColW(isLaptop);
    }
  }

  Widget _detailsSpanCell({required double height, required Widget child}) {
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: child,
    );
  }

  Widget _detailsStackedColumn({
    required List<Widget> children,
    Alignment alignment = Alignment.center,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(horizontal: 8),
    required bool isLaptop,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++)
            Container(
              height: _rowH(isLaptop),
              padding: isLaptop
                  ? const EdgeInsets.symmetric(horizontal: 4)
                  : padding,
              alignment: alignment,
              decoration: BoxDecoration(
                border: Border(
                  bottom: i == children.length - 1
                      ? BorderSide.none
                      : const BorderSide(color: AppColors.border),
                ),
              ),
              child: children[i],
            ),
        ],
      ),
    );
  }

  Widget _detailsText(
    String value, {
    TextAlign textAlign = TextAlign.left,
    required bool isLaptop,
  }) {
    return Text(
      value,
      textAlign: textAlign,
      style: AppTextStyles.tableData.copyWith(
        fontSize: isLaptop ? 12 : 14,
        // fontWeight: isLaptop ? FontWeight.w600 : FontWeight.w500,
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _detailsBadge({
    required String label,
    required Color bgColor,
    required Color textColor,
    required double width,
    required double height,
    double fontSize = 12,
  }) {
    return _Badge(
      bgColor: bgColor,
      textColor: textColor,
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              style: AppTextStyles.badgeText.copyWith(
                color: textColor,
                fontSize: fontSize,
                fontWeight: FontWeight.w500,
                height: 1,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsGroup(
    TnaDetailsGroup group,
    List<TnaDetailsItem> items,
    int startIndex,
    bool fitsFlex,
    bool isLaptop,
  ) {
    final groupHeight = items.length * _rowH(isLaptop);

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _detailsColumnSlot(
            _groupColW(isLaptop),
            fitsFlex,
            _detailsSpanCell(
              height: groupHeight,
              child: RotatedBox(
                quarterTurns: 3,
                child: Text(
                  group.label,
                  style: AppTextStyles.tableHeader.copyWith(
                    fontSize: isLaptop ? 12 : 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          // SL — zero-padded, centred
          _detailsColumnSlot(
            _indexColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              children: [
                for (var i = 0; i < items.length; i++)
                  _detailsText(
                    '${startIndex + i}'.padLeft(2, '0'),
                    textAlign: TextAlign.center,
                    isLaptop: isLaptop,
                  ),
              ],
            ),
          ),
          // Items
          _detailsColumnSlot(
            _itemColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.name, isLaptop: isLaptop),
              ],
            ),
          ),
          // UM
          _detailsColumnSlot(
            _umColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.unit, isLaptop: isLaptop),
              ],
            ),
          ),
          // Planned Date
          _detailsColumnSlot(
            _dateColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.plannedDate, isLaptop: isLaptop),
              ],
            ),
          ),
          // Actual Date
          _detailsColumnSlot(
            _dateColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.actualDate, isLaptop: isLaptop),
              ],
            ),
          ),
          // Required Qty
          _detailsColumnSlot(
            _qtyColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.requiredQty, isLaptop: isLaptop),
              ],
            ),
          ),
          // Pending Qty
          _detailsColumnSlot(
            _qtyColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              alignment: Alignment.centerLeft,
              children: [
                for (final item in items)
                  _detailsText(item.pendingQty, isLaptop: isLaptop),
              ],
            ),
          ),
          // Status badge
          _detailsColumnSlot(
            _statusColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              padding: const EdgeInsets.symmetric(horizontal: 5),
              children: [
                for (final item in items)
                  if (item.status case final status?)
                    _detailsBadge(
                      label: status.label,
                      bgColor: status.bgColor,
                      textColor: status.textColor,
                      width: _statusBadgeW(isLaptop),
                      height: _badgeH(isLaptop),
                      fontSize: 12,
                    )
                  else
                    _detailsText('-', isLaptop: isLaptop),
              ],
            ),
          ),
          // Timeline Status badge
          _detailsColumnSlot(
            _timelineColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              children: [
                for (final item in items)
                  if (item.timelineStatus case final timeline?)
                    _detailsBadge(
                      label: timeline.label,
                      bgColor: timeline.bgColor,
                      textColor: timeline.textColor,
                      width: _timelineBadgeW(isLaptop),
                      height: _badgeH(isLaptop),
                    )
                  else
                    _detailsText('-', isLaptop: isLaptop),
              ],
            ),
          ),
          // Risk — same solid pill as the T&A list
          _detailsColumnSlot(
            _riskColW(isLaptop),
            fitsFlex,
            _detailsStackedColumn(
              isLaptop: isLaptop,
              children: [
                for (final item in items)
                  _TnaRiskPill(risk: item.risk, isLaptop: isLaptop),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ChallanTableWidget (unchanged)
// ═══════════════════════════════════════════════════════════════════
const double _challanNumberColWidth = 130;
const double _challanSizeColWidth = 84;
const double _challanFileColWidth = 90;
const double _challanHeaderRowHeight = 36;
const double _challanDataRowHeight = 44;
const List<String> _challanSizeLabels = ['S', 'M', 'L', 'XL'];

Widget _challanColumnSlot(double width, double height, Widget child) =>
    Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppColors.border)),
      ),
      child: Center(child: child),
    );

Widget _challanQtyCell(int sizeIndex, ChallanQty qty, {bool bold = false}) {
  final varianceColor = sizeIndex.isEven
      ? AppColors.statusGoodText
      : AppColors.logoutRed;
  final baseStyle = AppTextStyles.tableData.copyWith(
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
  );
  return _challanColumnSlot(
    _challanSizeColWidth,
    _challanDataRowHeight,
    Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${qty.qty}', style: baseStyle),
          TextSpan(
            text: '(${qty.variance})',
            style: baseStyle.copyWith(color: varianceColor),
          ),
        ],
      ),
      softWrap: false,
      overflow: TextOverflow.visible,
    ),
  );
}

Widget _challanFileCell(String extension) => Row(
  mainAxisAlignment: MainAxisAlignment.center,
  mainAxisSize: MainAxisSize.min,
  children: [
    const Icon(Icons.insert_drive_file, size: 16, color: AppColors.logoutRed),
    const SizedBox(width: 4),
    Text(
      '.$extension',
      style: AppTextStyles.forecastTableCell.copyWith(
        color: AppColors.logoutRed,
      ),
    ),
    const SizedBox(width: 6),
    const Icon(
      Icons.file_download_outlined,
      size: 16,
      color: AppColors.primary,
    ),
  ],
);

class ChallanTableWidget extends StatelessWidget {
  final List<ChallanRecord> records;
  final List<ChallanQty> totals;

  const ChallanTableWidget({
    super.key,
    required this.records,
    required this.totals,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _ChallanHeader(),
              for (final record in records) _ChallanDataRow(record: record),
              _ChallanTotalRow(totals: totals),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChallanHeader extends StatelessWidget {
  const _ChallanHeader();

  Widget _singleBlock(String label, double width, {bool leftBorder = false}) =>
      Container(
        width: width,
        height: _challanHeaderRowHeight * 2,
        decoration: leftBorder
            ? const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.border)),
              )
            : null,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: AppTextStyles.tableHeader),
              const SizedBox(width: 4),
              const Icon(
                Icons.filter_list,
                size: 14,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      );

  Widget _groupBlock(String title) => Container(
    decoration: const BoxDecoration(
      border: Border(left: BorderSide(color: AppColors.border)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: _challanHeaderRowHeight,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.border)),
          ),
          child: Text(title, style: AppTextStyles.tableHeader),
        ),
        Row(
          children: [
            for (var i = 0; i < _challanSizeLabels.length; i++)
              Container(
                width: _challanSizeColWidth,
                height: _challanHeaderRowHeight,
                alignment: Alignment.center,
                decoration: i == 0
                    ? null
                    : const BoxDecoration(
                        border: Border(
                          left: BorderSide(color: AppColors.border),
                        ),
                      ),
                child: Text(
                  _challanSizeLabels[i],
                  style: AppTextStyles.tableHeader,
                ),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.tableHeaderBg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _singleBlock('Challan Number', _challanNumberColWidth),
          _groupBlock('Delivery Qty'),
          _groupBlock('Receive Qty'),
          _singleBlock('File', _challanFileColWidth, leftBorder: true),
        ],
      ),
    );
  }
}

class _ChallanDataRow extends StatelessWidget {
  final ChallanRecord record;

  const _ChallanDataRow({required this.record});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _challanNumberColWidth,
            height: _challanDataRowHeight,
            child: Center(
              child: Text(record.challanNumber, style: AppTextStyles.tableData),
            ),
          ),
          for (final entry in record.sizeQty.asMap().entries)
            _challanQtyCell(entry.key, entry.value),
          for (final entry in record.sizeQty.asMap().entries)
            _challanQtyCell(entry.key, entry.value),
          _challanColumnSlot(
            _challanFileColWidth,
            _challanDataRowHeight,
            _challanFileCell(record.fileExtension),
          ),
        ],
      ),
    );
  }
}

class _ChallanTotalRow extends StatelessWidget {
  final List<ChallanQty> totals;

  const _ChallanTotalRow({required this.totals});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.tableHeaderBg,
      child: Row(
        children: [
          SizedBox(
            width: _challanNumberColWidth,
            height: _challanDataRowHeight,
            child: Center(
              child: Text(
                'Total',
                style: AppTextStyles.tableData.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (final entry in totals.asMap().entries)
            _challanQtyCell(entry.key, entry.value, bold: true),
          for (final entry in totals.asMap().entries)
            _challanQtyCell(entry.key, entry.value, bold: true),
          _challanColumnSlot(
            _challanFileColWidth,
            _challanDataRowHeight,
            const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

/// Opens [url] full size in a dialog — the "look at the art work" step the
/// Art Work column and the Add/Edit Fabric upload cell share.
Future<void> showArtWorkPreview(BuildContext context, String url) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: Stack(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 720),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                color: AppColors.surface,
                padding: const EdgeInsets.all(8),
                child: InteractiveViewer(
                  child: Image.network(
                    url,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('Image could not be loaded'),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: const Icon(Icons.close, color: AppColors.textSecondary),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A table cell showing an item's artwork: the image as a small thumbnail
/// that opens full size on tap (see [showArtWorkPreview]), or the same
/// placeholder icon the column used before when [url] is empty.
class ArtWorkCell extends StatelessWidget {
  final String url;
  final bool isLaptop;

  const ArtWorkCell({super.key, required this.url, this.isLaptop = false});

  @override
  Widget build(BuildContext context) {
    final size = isLaptop ? 24.0 : 30.0;
    if (url.isEmpty) {
      return Icon(
        Icons.image_outlined,
        size: isLaptop ? 18 : 22,
        color: AppColors.textSecondary,
      );
    }
    return Tooltip(
      message: 'View art work',
      child: InkWell(
        onTap: () => showArtWorkPreview(context, url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Image.network(
            url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Icon(
              Icons.broken_image_outlined,
              size: isLaptop ? 18 : 22,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// The cell behind [AddRowField.image]: picks an image, uploads it through
/// POST /upload/item-image (backend2/fileuploader/item_image.go — it
/// converts whatever was picked to WebP), and reports the hosted URL back
/// with [onChanged] so the popup's row holds the URL as that field's value.
/// Once set, the thumbnail opens the image full size on tap and the ✕
/// clears it.
/// The cell behind [AddRowField.suggestedText]: a [TableTextField] that,
/// while focused, lists [suggestions] under it — all of them while it is
/// empty, then those containing what has been typed (ignoring case).
/// Picking one fills the cell; anything else typed is kept as it is.
///
/// The list is worked out afresh every time it is drawn, so it follows the
/// rest of the row (a changed Category) even when this cell's own text
/// hasn't changed — which RawAutocomplete, caching its options until the
/// text changes, did not.
class _AddRowSuggestedCell extends StatefulWidget {
  final String hintText;
  final TextEditingController controller;
  final List<String> Function() suggestions;

  const _AddRowSuggestedCell({
    required this.hintText,
    required this.controller,
    required this.suggestions,
  });

  @override
  State<_AddRowSuggestedCell> createState() => _AddRowSuggestedCellState();
}

class _AddRowSuggestedCellState extends State<_AddRowSuggestedCell> {
  final FocusNode _focusNode = FocusNode();
  final OverlayPortalController _list = OverlayPortalController();
  final LayerLink _link = LayerLink();

  /// The cell's width, so the list opens at least as wide as the cell.
  double _cellWidth = 0;

  /// Closes the list shortly after the field loses focus (see
  /// [_onFocusChange]).
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(_AddRowSuggestedCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTextChange);
      widget.controller.addListener(_onTextChange);
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.controller.removeListener(_onTextChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    _hideTimer?.cancel();
    if (_focusNode.hasFocus) {
      _list.show();
      return;
    }
    // Not at once: on web the browser blurs the field as soon as the mouse
    // goes down on the list, and closing it then would swallow the click.
    _hideTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted && !_focusNode.hasFocus) _list.hide();
    });
  }

  /// Redraws the list as the user types (it filters on the text).
  void _onTextChange() {
    if (!_focusNode.hasFocus) return;
    if (!_list.isShowing) _list.show();
    setState(() {});
  }

  void _pick(String option) {
    widget.controller.value = TextEditingValue(
      text: option,
      selection: TextSelection.collapsed(offset: option.length),
    );
    _focusNode.unfocus();
  }

  List<String> _matching() {
    final query = widget.controller.text.trim().toLowerCase();
    final all = widget.suggestions();
    if (query.isEmpty) return all;
    return [
      for (final s in all)
        if (s.toLowerCase().contains(query) && s.toLowerCase() != query) s,
    ];
  }

  Widget _buildList(BuildContext context) {
    final options = _matching();
    if (options.isEmpty) return const SizedBox.shrink();
    final isLaptop = Responsive.getDeviceType(context) == DeviceType.laptop;
    final optionStyle = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      color: AppColors.textPrimary,
      fontWeight: FontWeight.w500,
    );
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      offset: const Offset(0, 2),
      child: Align(
        alignment: Alignment.topLeft,
        // Part of the field's tap region: a mouse press on the list must not
        // unfocus the field (which would close the list before the click).
        child: TextFieldTapRegion(
          child: Material(
            color: const Color(0xFFF9FAFB),
            elevation: 8,
            borderRadius: BorderRadius.circular(4),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              // At least the cell's width; long suggestions wrap rather than
              // end in "…".
              constraints: BoxConstraints(
                minWidth: _cellWidth,
                maxWidth: _cellWidth < 320 ? 320 : _cellWidth,
                maxHeight: 220,
              ),
              child: ListView(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                children: [
                  for (final option in options)
                    // A mouse picks on press, before the browser's blur
                    // can close the list; touch picks on tap, so dragging
                    // to scroll the list doesn't pick anything.
                    Listener(
                      onPointerDown: (event) {
                        if (event.kind == PointerDeviceKind.mouse) {
                          _pick(option);
                        }
                      },
                      child: InkWell(
                        canRequestFocus: false,
                        onTap: () => _pick(option),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: isLaptop ? 12 : 16,
                            vertical: 8,
                          ),
                          child: Text(option, style: optionStyle),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _cellWidth = constraints.maxWidth;
      return CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _list,
          overlayChildBuilder: _buildList,
          child: TableTextField(
            hintText: widget.hintText,
            controller: widget.controller,
            focusNode: _focusNode,
          ),
        ),
      );
    },
  );
}

/// The read-only cell of an [AddRowField.generated] column: the text worked
/// out from the rest of the row, or [hintText] in the usual pale hint colour
/// while there is nothing to work out yet.
class _AddRowGeneratedCell extends StatelessWidget {
  final String hintText;
  final String text;
  final bool isLaptop;
  final bool centered;

  const _AddRowGeneratedCell({
    required this.hintText,
    required this.text,
    required this.isLaptop,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final empty = text.isEmpty;
    // Grey either way: the cell is filled by the system, not typed in.
    final style = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      color: AppColors.textSecondary,
    );
    return Tooltip(
      message: empty ? '' : text,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: isLaptop ? 8 : 12),
        child: Align(
          alignment: centered ? Alignment.center : Alignment.centerLeft,
          child: Text(
            empty ? hintText : text,
            style: style,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// A cell tapped rather than typed in: it shows what its popup last left
/// behind (or [hintText] while empty) and opens that popup on tap. The
/// value lives in the same controller every other text cell uses, so the
/// submitted row needs no special case for it.
class _AddRowOpenerCell extends StatelessWidget {
  final String hintText;
  final String value;
  final String Function(String value)? display;
  final VoidCallback onTap;
  final bool isLaptop;
  final bool centered;

  const _AddRowOpenerCell({
    required this.hintText,
    required this.value,
    required this.onTap,
    this.display,
    this.isLaptop = false,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    final empty = value.isEmpty;
    final text = empty ? hintText : (display?.call(value) ?? value);
    final style = AppTextStyles.dropdownLabel.copyWith(
      fontSize: isLaptop ? 12 : 14,
      color: empty ? AppColors.textSecondary : AppColors.primary,
    );
    return InkWell(
      onTap: onTap,
      child: SizedBox(
        height: isLaptop ? 32 : 40,
        child: Row(
          mainAxisAlignment: centered
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            SizedBox(width: isLaptop ? 6 : 8),
            Flexible(
              child: Text(
                text,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: isLaptop ? 4 : 6),
            Icon(
              Icons.open_in_new,
              size: isLaptop ? 13 : 15,
              color: empty ? AppColors.textSecondary : AppColors.primary,
            ),
            SizedBox(width: isLaptop ? 6 : 8),
          ],
        ),
      ),
    );
  }
}

class _AddRowImageCell extends StatefulWidget {
  final String hintText;
  final String value;
  final ValueChanged<String> onChanged;
  final bool isLaptop;

  /// Shows the picture but does not let it be picked or cleared — the
  /// cell is filled from elsewhere.
  final bool readOnly;

  const _AddRowImageCell({
    required this.hintText,
    required this.value,
    required this.onChanged,
    this.isLaptop = false,
    this.readOnly = false,
  });

  @override
  State<_AddRowImageCell> createState() => _AddRowImageCellState();
}

class _AddRowImageCellState extends State<_AddRowImageCell> {
  final FetchApi _fetchApi = FetchApi();
  bool _uploading = false;

  // Why the last pick or upload failed, drawn in the cell itself: a SnackBar
  // would sit on the page behind this popup and never be seen.
  String? _error;

  // What backend2's item-image endpoint accepts.
  static const _allowedExtensions = {'jpg', 'jpeg', 'png', 'jfif'};

  @override
  void dispose() {
    _fetchApi.close();
    super.dispose();
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    final picked = await FilePicker.pickFile(type: FileType.image);
    if (picked == null) return;
    final ext = picked.name.split('.').last.toLowerCase();
    if (!_allowedExtensions.contains(ext)) {
      setState(() => _error = 'Use a jpg, png or jfif image');
      return;
    }
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final url = await _fetchApi.uploadItemImage(bytes, picked.name);
      if (!mounted) return;
      widget.onChanged(url);
    } catch (e) {
      if (!mounted) return;
      final detail = e.toString().replaceFirst(RegExp(r'^w*Exception:s*'), '');
      setState(
        () => _error = detail.isEmpty
            ? 'Upload failed'
            : 'Upload failed: $detail',
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // The same fixed height TableTextField/TableSelectField give the cells
    // either side of this one (input_form_fields.dart) — without it the
    // upload control is taller than the popup's row and gets clipped.
    final fieldHeight = widget.isLaptop ? 32.0 : 40.0;
    final iconSize = widget.isLaptop ? 15.0 : 18.0;
    final labelStyle = AppTextStyles.tableData.copyWith(
      fontWeight: FontWeight.w400,
      fontSize: widget.isLaptop ? 12 : 14,
      color: AppColors.textSecondary,
    );

    return SizedBox(
      height: fieldHeight,
      child: Center(child: _content(iconSize, labelStyle, fieldHeight)),
    );
  }

  Widget _content(double iconSize, TextStyle labelStyle, double fieldHeight) {
    if (_uploading) {
      return SizedBox(
        width: iconSize,
        height: iconSize,
        child: const CircularProgressIndicator(strokeWidth: 2),
      );
    }
    // Nothing uploaded yet: the same borderless icon + label the other
    // in-table upload cells use (see FileUploadCell in file_upload_widget).
    if (widget.value.isEmpty) {
      return InkWell(
        onTap: widget.readOnly ? null : _pickAndUpload,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.add_photo_alternate_outlined,
              size: iconSize,
              color: AppColors.textSecondary.withValues(alpha: 0.6),
            ),
            SizedBox(width: widget.isLaptop ? 4 : 6),
            Flexible(
              child: Text(
                _error ?? widget.hintText,
                style: labelStyle.copyWith(
                  color: _error != null
                      ? Colors.red
                      : AppColors.textSecondary.withValues(alpha: 0.6),
                  fontSize: _error != null ? 11 : null,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }
    // Uploaded: the artwork itself, opening full size on tap, with a ✕ to
    // clear it (re-uploading is clear-then-pick, so the cell stays narrow
    // enough for the column).
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: 'View art work',
          child: InkWell(
            onTap: () => showArtWorkPreview(context, widget.value),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.network(
                widget.value,
                width: fieldHeight - 12,
                height: fieldHeight - 12,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Icon(
                  Icons.broken_image_outlined,
                  size: iconSize,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
        if (!widget.readOnly) ...[
          SizedBox(width: widget.isLaptop ? 4 : 6),
          Tooltip(
            message: 'Remove image',
            child: InkWell(
              onTap: () => widget.onChanged(''),
              child: Icon(
                Icons.close,
                size: iconSize,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Wraps a horizontal [SingleChildScrollView] so a mouse drag that starts
/// off any text scrolls it sideways, while a drag that starts on text is left
/// to the surrounding selection area (select / copy). Touch, trackpad and
/// the scrollbar scroll it as usual.
class _DragScrollOffText extends StatefulWidget {
  final SingleChildScrollView child;

  /// The scroll view's controller, when the caller owns one (a table with
  /// a scrollbar shares it, so the thumb can be dragged). Without it this
  /// widget keeps a controller of its own.
  final ScrollController? controller;

  const _DragScrollOffText({required this.child, this.controller});

  @override
  State<_DragScrollOffText> createState() => _DragScrollOffTextState();
}

class _DragScrollOffTextState extends State<_DragScrollOffText> {
  ScrollController? _own;
  bool _scrolling = false;

  ScrollController get _controller =>
      widget.controller ?? (_own ??= ScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  bool _isOnText(PointerDownEvent event) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(result, event.position, event.viewId);
    return result.path.any((entry) => entry.target is RenderParagraph);
  }

  @override
  Widget build(BuildContext context) {
    final scrollView = SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      child: widget.child.child,
    );
    return Listener(
      onPointerDown: (event) => _scrolling =
          event.kind == PointerDeviceKind.mouse &&
          event.buttons == kPrimaryMouseButton &&
          !_isOnText(event),
      onPointerMove: (event) {
        if (!_scrolling || !_controller.hasClients) return;
        final position = _controller.position;
        position.jumpTo(
          (position.pixels - event.delta.dx).clamp(
            position.minScrollExtent,
            position.maxScrollExtent,
          ),
        );
      },
      onPointerUp: (_) => _scrolling = false,
      onPointerCancel: (_) => _scrolling = false,
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(
          dragDevices: {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
            PointerDeviceKind.trackpad,
          },
        ),
        child: scrollView,
      ),
    );
  }
}

/// A table too wide for its space, scrolled sideways. It owns the scroll
/// controller so the scrollbar's thumb can be dragged (a [Scrollbar]
/// without one only reports the position, it cannot drive it), and turns
/// the mouse wheel over the table into horizontal scrolling — a wheel is
/// vertical, and the table has nothing vertical to scroll.
class _HorizontalScrollArea extends StatefulWidget {
  final Widget child;
  final double width;

  /// Whether the scrollbar is drawn under the table.
  final bool showScrollbar;

  /// Whether a mouse drag that starts on text is left to the surrounding
  /// selection area instead of scrolling ([_DragScrollOffText]).
  final bool dragOffText;

  const _HorizontalScrollArea({
    required this.child,
    required this.width,
    required this.showScrollbar,
    required this.dragOffText,
  });

  @override
  State<_HorizontalScrollArea> createState() => _HorizontalScrollAreaState();
}

class _HorizontalScrollAreaState extends State<_HorizontalScrollArea> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_controller.hasClients) return;
    final delta = event.scrollDelta.dx != 0
        ? event.scrollDelta.dx
        : event.scrollDelta.dy;
    if (delta == 0) return;
    final position = _controller.position;
    position.jumpTo(
      (position.pixels + delta).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sized = SizedBox(width: widget.width, child: widget.child);
    Widget scrollView = SingleChildScrollView(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      child: sized,
    );

    // The app lets a mouse drag any scrollable (AppScrollBehavior), which
    // would scroll a wide table instead of selecting its text. In a table
    // whose text can be selected, a drag that starts off the text scrolls
    // it and one that starts on text selects; elsewhere any drag scrolls.
    if (widget.dragOffText) {
      scrollView = _DragScrollOffText(
        controller: _controller,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: sized,
        ),
      );
    }

    scrollView = Listener(onPointerSignal: _onPointerSignal, child: scrollView);

    if (!widget.showScrollbar) return scrollView;

    // A light thumb that stays light while hovered or dragged, and is only
    // there while the table is being scrolled (it fades out afterwards).
    return ScrollbarTheme(
      data: ScrollbarTheme.of(context).copyWith(
        thumbColor: WidgetStateProperty.all(
          Colors.black.withValues(alpha: 0.15),
        ),
      ),
      child: Scrollbar(
        controller: _controller,
        thumbVisibility: false,
        trackVisibility: false,
        interactive: true,
        notificationPredicate: (notification) =>
            notification.metrics.axis == Axis.horizontal,
        child: scrollView,
      ),
    );
  }
}

/// A table's own [SelectionArea] whose highlight goes away when a click lands
/// outside it (like [SelectableOverflowText] does), so a selection in one
/// table does not stay behind when another one is used.
class _ClearOnOutsideTap extends StatefulWidget {
  final Widget child;

  const _ClearOnOutsideTap({required this.child});

  @override
  State<_ClearOnOutsideTap> createState() => _ClearOnOutsideTapState();
}

class _ClearOnOutsideTapState extends State<_ClearOnOutsideTap> {
  final _area = GlobalKey<SelectionAreaState>();

  @override
  Widget build(BuildContext context) {
    // The page already has one selection area (AppSelectionArea in
    // PageLayout): join it, so a drag runs across this table and the rest
    // of the page instead of stopping at the table's edge.
    if (SelectableTextGroup.isInside(context)) return widget.child;

    // No page-wide area (a dialog, a standalone table): keep the table's own
    // selection, cut off from outer groups, cleared by a click outside.
    return TapRegion(
      onTapOutside: (_) =>
          _area.currentState?.selectableRegion.clearSelection(),
      child: SelectionArea(
        key: _area,
        child: SelectableGroupBoundary(child: widget.child),
      ),
    );
  }
}

/// Asks the user to confirm the past Ship Dates / PCDs on [sections]' POs
/// (see [AddPoSectionState.pastDateWarnings]). True when there are none or
/// the user confirms; false when they go back to change them.
Future<bool> confirmPastPoDates(
  BuildContext context,
  Iterable<GlobalKey<AddPoSectionState>> sections,
) async {
  final warnings = [
    for (final key in sections) ...?key.currentState?.pastDateWarnings(),
  ];
  if (warnings.isEmpty) return true;
  final confirmed = await showConfirmationPopup(
    context,
    message:
        'These dates are already in the past:\n${warnings.join('\n')}\n\n'
        'Save them anyway?',
  );
  return confirmed == true;
}
