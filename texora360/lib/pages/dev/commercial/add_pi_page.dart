import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:texora360/theme/app_colors.dart';
import 'package:texora360/theme/app_text_styles.dart';
import 'package:texora360/utility/responsive.dart';
import 'package:texora360/widgets/breadcrumb.dart';
import 'package:texora360/widgets/buttons.dart';
import 'package:texora360/widgets/header_title.dart';
import 'package:texora360/widgets/icon_widgets.dart';
import 'package:texora360/widgets/page_layout.dart';
import 'package:texora360/widgets/universal_table_widget.dart';

/// Local Add PI form. The option lists and associated items are demo data
/// until the PI API is connected.
class AddPiPage extends StatefulWidget {
  const AddPiPage({super.key});

  @override
  State<AddPiPage> createState() => _AddPiPageState();
}

class _AddPiPageState extends State<AddPiPage> {
  static const _suppliers = [
    'Select a supplier',
    'Etasia Interlinings Ltd.',
    'Denim Innovations Inc.',
    'Trendy Textiles Ltd.',
  ];
  static const _styles = ['-', 'H83004', 'H93005', 'H83006'];
  static const _csNumbers = ['-', 'G26-011', 'G26-012', 'G26-013'];
  static const _types = ['Regular with supplementary', 'Regular', 'Supplementary'];
  static const _terms = ['Select term', '30 Days', '60 Days', 'LC at sight'];

  final _piNumber = TextEditingController();
  final _totalQty = TextEditingController();
  final _totalValue = TextEditingController();
  final _comment = TextEditingController();
  final List<_PiItem> _items = List.generate(10, (_) => _PiItem());
  String _piType = _types.first;
  bool _showSupplementaryFields = false;
  String _supplier = _suppliers.first;
  String _currency = 'Select Currency';
  String _paymentTerm = _terms.first;
  DateTime? _receivedDate;
  String? _attachmentName;
  String? _supplementaryName;
  String? _autoExtractName;

  @override
  void dispose() {
    _piNumber.dispose();
    _totalQty.dispose();
    _totalValue.dispose();
    _comment.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  Future<void> _pickFile(ValueChanged<String?> onPicked) async {
    final files = await FilePicker.pickFiles();
    if (!mounted || files.isEmpty) return;
    onPicked(files.first.name);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _receivedDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) setState(() => _receivedDate = picked);
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String get _dateLabel => _receivedDate == null
      ? 'Select a date'
      : '${_receivedDate!.day.toString().padLeft(2, '0')}/${_receivedDate!.month.toString().padLeft(2, '0')}/${_receivedDate!.year}';

  @override
  Widget build(BuildContext context) {
    return PageLayout(
      // Keep the same shell contract as the existing PI list page: PageLayout
      // allocates the area beside the sidebar, then this page fills that area.
      content: SafeArea(
        child: Padding(
          padding: Responsive.pagePadding(context),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 1050;
              return Column(
                children: [
                  _topBar(compact),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(
                      primary: false,
                      child: Column(
                        children: [
                          _detailsPanel(compact),
                          const SizedBox(height: 10),
                          _associatedItems(),
                          const SizedBox(height: 14),
                          Center(
                            child: PrimaryButton(
                              label: 'Submit',
                              onPressed: _submit,
                              width: 100,
                              height: 38,
                              borderRadius: 4,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _topBar(bool compact) => LayoutBuilder(builder: (context, constraints) {
    final actions = Wrap(
      alignment: compact ? WrapAlignment.start : WrapAlignment.end,
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _topAction('Export', Icons.file_download_outlined, () => _message('Export is ready when PI data is connected.')),
        _topAction('Print', Icons.print_outlined, () => _message('Print preview is not connected yet.')),
        _topAction('save Draft', null, () => _message('PI draft saved locally.')),
        _topAction('Add supplier Terms & Condition', null, _showTermsDialog),
        PrimaryButton(label: 'Submit', onPressed: _submit, height: 34, borderRadius: 3, padding: const EdgeInsets.symmetric(horizontal: 18), fontSize: 11),
        const NotificationIconButton(),
        const ChatIconButton(),
      ],
    );
    final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
      HeaderTitle(title: 'Add PI'),
      Breadcrumb(crumbs: ['Dashboard', 'PI Management', 'Awaiting PI Submission', 'Add PI']),
    ]);
    if (compact) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: 10), actions]);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(width: 12), Expanded(child: actions)]);
  });

  Widget _topAction(String label, IconData? icon, VoidCallback onTap) =>
      SecondaryButton(label: label, icon: icon, onPressed: onTap, height: 32, padding: const EdgeInsets.symmetric(horizontal: 10), fontSize: 10, borderRadius: 3);

  Widget _detailsPanel(bool compact) {
    final fields = [
      _field('PI Number', _textBox(_piNumber, 'Enter PI number')),
      _field(
        'PI Type',
        _dropdown(
          _piType,
          _types,
          (value) => setState(() {
            _piType = value;
            // The second PI Type state in the supplied design adds these
            // fields regardless of which PI Type option was selected.
            _showSupplementaryFields = true;
          }),
        ),
      ),
      _field('PI Receive Date', _dateBox()),
      _field('Supplier', _dropdown(_supplier, _suppliers, (v) => setState(() => _supplier = v))),
      _field('Total PI Qty', _textBox(_totalQty, 'Enter PI qty', numeric: true)),
      _field('Total PI Value', _textBox(_totalValue, 'Enter PI value', numeric: true)),
      _field('Currency', _dropdown(_currency, const ['Select Currency', 'USD', 'EUR', 'BDT'], (v) => setState(() => _currency = v))),
      _field('Payment Term', _dropdown(_paymentTerm, _terms, (v) => setState(() => _paymentTerm = v))),
    ];
    return _panel(
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 820) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 8, runSpacing: 8, children: [for (final f in fields) SizedBox(width: (c.maxWidth - 16) / 2, child: f)]),
            const SizedBox(height: 9),
            _uploadField('Attachment', _attachmentName, (v) => setState(() => _attachmentName = v)),
            if (_showSupplementaryFields) ...[
              const SizedBox(height: 9),
              _field('Supplementary Comment', _textBox(_comment, 'Your text here...', maxLines: 3)),
              const SizedBox(height: 9),
              _uploadField('Add Supplementary file', _supplementaryName, (v) => setState(() => _supplementaryName = v)),
            ],
            const SizedBox(height: 9), _autoExtract(),
          ]);
        }
        final formWidth = c.maxWidth * .81 - 14;
        final attachmentWidth = formWidth * .20;
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 7,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(children: [
                    Row(children: [
                      for (final field in fields.take(3)) ...[
                        Expanded(child: field),
                        if (field != fields[2]) const SizedBox(width: 8),
                      ],
                    ]),
                    const SizedBox(height: 22),
                    Row(children: [
                      for (var i = 3; i < fields.length; i++) ...[
                        Expanded(child: fields[i]),
                        if (i < fields.length - 1) const SizedBox(width: 8),
                      ],
                    ]),
                  ]),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: attachmentWidth,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 0),
                    child: _uploadField('Attachment', _attachmentName, (v) => setState(() => _attachmentName = v), height: 138),
                  ),
                ),
              ]),
              if (_showSupplementaryFields) ...[
                const SizedBox(height: 10),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _field('Supplementary Comment', _textBox(_comment, 'Your text here...', maxLines: 3, height: 138))),
                  const SizedBox(width: 10),
                  SizedBox(width: attachmentWidth, child: _uploadField('Add Supplementary file', _supplementaryName, (v) => setState(() => _supplementaryName = v), height: 138)),
                ]),
              ],
            ]),
          ),
          const SizedBox(width: 14),
          SizedBox(width: c.maxWidth * .19, child: _autoExtract()),
        ]);
      }),
    );
  }

  Widget _associatedItems() => _panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [Text('Associated Item', style: AppTextStyles.sectionTitle.copyWith(fontSize: 14)), const SizedBox(width: 8), InkWell(onTap: () => setState(() => _items.add(_PiItem())), child: const CircleAvatar(radius: 9, backgroundColor: Color(0xFF5878F8), child: Icon(Icons.add, size: 14, color: Colors.white)))]),
    const SizedBox(height: 8),
    LayoutBuilder(builder: (context, c) {
      // Keep the PI columns at the proportions shown in the design on
      // narrower workspaces; the enclosing horizontal scroller contains
      // this page-local minimum without affecting the shared table widget.
      const minWidth = 1500.0;
      final tableWidth = c.maxWidth < minWidth ? minWidth : c.maxWidth;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: tableWidth,
          height: _items.length * 39.0 + 58,
          child: Column(children: [
            _varianceGroupHeader(),
            Expanded(child: UniversalTableWidget<_PiItem>(
        pageKey: 'add_pi_associated_items', rows: _items, rowHeight: 39, headerHeight: 1, pinHeader: true, emptyText: 'Add an associated item.',
        columns: [
          UniversalListColumn<_PiItem>.serial(label: '', flex: 4),
          _tableColumn('', 8, (r) => r.style, (r) => _smallDropdown(r.style, _styles, (v) => setState(() => r.style = v))),
          _tableColumn('', 8, (r) => r.cs, (r) => _smallDropdown(r.cs, _csNumbers, (v) => setState(() => r.cs = v))),
          _tableColumn('', 13, (r) => r.itemName, (_) => _cellHint('Generate item name')),
          _tableColumn('', 14, (r) => r.piItemName, (r) => _cellInput(r.piItemName, (v) => r.piItemName = v, 'Enter a name')),
          _tableColumn('', 7, (r) => r.approved, (_) => _cellHint('Generate')),
          _tableColumn('', 8, (r) => r.balance, (_) => _cellHint('Generate qty')),
          _tableColumn('', 9, (r) => r.qty, (r) => _cellInput(r.qty, (v) => r.qty = v, 'Enter pi qty', numeric: true), suffix: 'PCs'),
          _tableColumn('', 10, (r) => r.value, (r) => _cellInput(r.value, (v) => r.value = v, 'Enter pi value', numeric: true), suffix: 'USD'),
          _tableColumn('', 8, (r) => r.price, (_) => _cellHint('Generate price')),
          _tableColumn(
            '',
            7,
            (r) => r.varianceQty,
            (_) => _cellHint('Generate'),
          ),
          _tableColumn(
            '',
            7,
            (r) => r.varianceValue,
            (_) => _cellHint('Generate'),
          ),
          _tableColumn('', 6, (_) => '', (r) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _actionIcon(Icons.content_copy, const Color(0xFF5878F8), () => setState(() { final index = _items.indexOf(r); _items.insert(index + 1, r.copy()); })),
            const SizedBox(width: 5), _actionIcon(Icons.delete_outline, const Color(0xFFE53935), () => setState(() { if (_items.length > 1) { r.dispose(); _items.remove(r); } })),
          ])),
        ],
      )),
          ]),
        ),
      );
    }),
  ]));

  Widget _varianceGroupHeader() {
    const labels = [
      ('SL', 4), ('Style Number', 8), ('CS Number', 8), ('Item Name', 13),
      ('Item Name as per PI', 14), ('Approved Unit Price', 7),
      ('Balance Qty', 8), ('Current PI Qty', 9), ('Current PI Value', 10),
      ('PI Price /Unit', 8),
    ];
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
      child: SizedBox(
        height: 52,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final entry in labels)
            Expanded(flex: entry.$2, child: _standaloneHeader(entry.$1)),
          Expanded(
            flex: 14,
            child: Column(children: [
              Expanded(flex: 1, child: _headerCell('Variance')),
              Expanded(flex: 1, child: Row(children: [
                Expanded(child: _headerCell('QTY')),
                Expanded(child: _headerCell('Value')),
              ])),
            ]),
          ),
          Expanded(flex: 6, child: _standaloneHeader('Action')),
        ]),
      ),
    );
  }

  Widget _standaloneHeader(String label) => _headerCell(label, doubleHeight: true);

  Widget _headerCell(String label, {bool doubleHeight = false}) => Container(
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    decoration: BoxDecoration(
      color: const Color(0xFFF8F9FA),
      border: Border.all(color: AppColors.border, width: 0.5),
    ),
    child: Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: Color(0xFF3E3E3E)), maxLines: doubleHeight ? 3 : 1, overflow: TextOverflow.ellipsis),
  );

  UniversalListColumn<_PiItem> _tableColumn(String label, int flex, String Function(_PiItem) value, Widget Function(_PiItem) builder, {String? suffix}) => UniversalListColumn<_PiItem>(
    label: label, flex: flex, valueOf: value, textAlign: TextAlign.center,
    cellBuilder: (context, row) => suffix == null ? builder(row) : Row(children: [Expanded(child: builder(row)), Padding(padding: const EdgeInsets.only(right: 4), child: Text(suffix, style: const TextStyle(fontSize: 9)))]),
  );

  Widget _panel({required Widget child}) => Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(7), border: Border.all(color: AppColors.border)), child: child);
  Widget _field(String label, Widget control) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: AppTextStyles.fieldLabel.copyWith(fontSize: 12)), const SizedBox(height: 6), control]);
  Widget _textBox(TextEditingController controller, String hint, {bool numeric = false, int maxLines = 1, double height = 46}) => SizedBox(height: height, child: TextField(controller: controller, keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text, maxLines: maxLines, style: const TextStyle(fontSize: 13), decoration: _decoration(hint)));
  InputDecoration _decoration(String hint) => InputDecoration(hintText: hint, hintStyle: const TextStyle(color: Color(0xFF999999), fontSize: 12), filled: true, fillColor: const Color(0xFFF9FAFB), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFDDE0E3))), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFFDDE0E3))), isDense: true);
  Widget _dropdown(String value, List<String> options, ValueChanged<String> onChanged) => SizedBox(height: 46, child: DropdownButtonFormField<String>(initialValue: value, isExpanded: true, iconSize: 16, style: const TextStyle(fontSize: 13, color: Color(0xFF333333)), decoration: _decoration(''), items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) { if (v != null) onChanged(v); }));
  Widget _dateBox() => SizedBox(height: 46, child: InkWell(onTap: _pickDate, child: InputDecorator(decoration: _decoration(''), child: Row(children: [Expanded(child: Text(_dateLabel, style: TextStyle(fontSize: 13, color: _receivedDate == null ? Colors.grey : Colors.black87))), const Icon(Icons.calendar_today_outlined, size: 16)]))));
  Widget _uploadField(String label, String? filename, ValueChanged<String?> setName, {double height = 82}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: AppTextStyles.fieldLabel.copyWith(fontSize: 12)), const SizedBox(height: 6), InkWell(onTap: () => _pickFile(setName), child: Container(width: double.infinity, height: height, decoration: BoxDecoration(color: const Color(0xFFFAFAFA), border: Border.all(color: const Color(0xFFCCCCCC)), borderRadius: BorderRadius.circular(6)), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.upload_file_outlined, size: 18), const SizedBox(height: 5), Text(filename ?? 'Upload a file', style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis), const Text('Drag and drop files here', style: TextStyle(fontSize: 11, color: Colors.grey))])))]);
  Widget _autoExtract() => InkWell(onTap: () => _pickFile((v) { setState(() => _autoExtractName = v); if (v != null) _message('File selected for AI extraction.'); }), child: Container(width: double.infinity, height: 198, decoration: BoxDecoration(color: const Color(0xFFEEF3FF), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFF9DB4FF))), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.auto_awesome, color: Color(0xFF5878F8), size: 19), const SizedBox(height: 5), Text(_autoExtractName ?? 'Upload your PI file', style: const TextStyle(fontSize: 10, color: Color(0xFF5878F8))), const Text('Create your PI file using AI', style: TextStyle(fontSize: 9, color: Color(0xFF8298E8)))])));
  Widget _smallDropdown(String value, List<String> options, ValueChanged<String> onChanged) => DropdownButtonHideUnderline(child: DropdownButton<String>(value: value, isExpanded: true, isDense: true, iconSize: 12, style: const TextStyle(fontSize: 9, color: Color(0xFF333333)), items: options.map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis))).toList(), onChanged: (v) { if (v != null) onChanged(v); }));
  Widget _cellInput(String value, ValueChanged<String> changed, String hint, {bool numeric = false}) => TextFormField(initialValue: value, onChanged: changed, keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text, style: const TextStyle(fontSize: 9), decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(fontSize: 8, color: Colors.grey), isDense: true, border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6)));
  Widget _cellHint(String text) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(text, style: const TextStyle(fontSize: 8, color: Colors.grey), overflow: TextOverflow.ellipsis));
  Widget _actionIcon(IconData icon, Color color, VoidCallback onTap) => InkWell(onTap: onTap, child: CircleAvatar(radius: 8, backgroundColor: color, child: Icon(icon, size: 10, color: Colors.white)));

  void _submit() {
    if (_piNumber.text.trim().isEmpty) {
      _message('Enter a PI number before submitting.');
      return;
    }
    _message('PI ${_piNumber.text.trim()} submitted (demo).');
  }

  Future<void> _showTermsDialog() async {
    await showDialog<void>(context: context, builder: (context) => AlertDialog(title: const Text('Supplier Terms & Condition'), content: const Text('Supplier terms and conditions will be available here.'), actions: [TextButton(onPressed: () => context.pop(), child: const Text('Close'))]));
  }
}

class _PiItem {
  String style = '-';
  String cs = '-';
  String piItemName = '';
  String qty = '';
  String value = '';
  String approved = 'Generate';
  String balance = 'Generate qty';
  String price = 'Generate price';
  String varianceQty = 'Generate';
  String varianceValue = 'Generate';
  String get itemName => style == '-' ? 'Generate item name' : 'Lining Fabric';
  _PiItem copy() => _PiItem()..style = style..cs = cs..piItemName = piItemName..qty = qty..value = value;
  void dispose() {}
}

