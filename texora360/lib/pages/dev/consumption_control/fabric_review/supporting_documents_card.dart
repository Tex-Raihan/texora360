import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../model/consumption_control/fabric_review_document_model.dart';
import '../../../../services/fetchapi.dart';
import '../../../../theme/app_colors.dart';
import '../../../../theme/app_text_styles.dart';
import '../../../../utility/file_download.dart';
import '../../../../utility/responsive.dart';
import '../../../../widgets/file_upload_widget.dart';
import '../../../../widgets/selecting_and_copying_text.dart';
import '../../../../widgets/universal_table_widget.dart';

/// One row of the Supporting Documents table, backed by a saved document
/// record when [id] is nonzero.
class _Document {
  final TextEditingController name;
  int id;
  String fileUrl;
  String? fileName;
  int fileSize;
  DateTime? uploadedAt;
  String uploadedBy;
  bool busy = false;
  Timer? nameSaveTimer;
  Future<FabricReviewDocument>? createRequest;

  _Document({
    required String name,
    this.id = 0,
    this.fileUrl = '',
    this.fileName,
    this.fileSize = 0,
    this.uploadedAt,
    this.uploadedBy = '',
  }) : name = TextEditingController(text: name);

  factory _Document.fromModel(FabricReviewDocument document) => _Document(
    id: document.id,
    name: document.documentName,
    fileUrl: document.fileUrl,
    fileName: document.fileName.isEmpty ? null : document.fileName,
    fileSize: document.fileSize,
    uploadedAt: document.uploadedAt,
    uploadedBy: document.uploadedByName,
  );

  void apply(FabricReviewDocument document) {
    id = document.id;
    fileUrl = document.fileUrl;
    fileName = document.fileName.isEmpty ? null : document.fileName;
    fileSize = document.fileSize;
    uploadedAt = document.uploadedAt;
    uploadedBy = document.uploadedByName;
  }

  void dispose() {
    nameSaveTimer?.cancel();
    name.dispose();
  }
}

/// Supporting Documents for a fabric line. Names and uploaded files are
/// persisted as the user edits them; the backend locks rows after submission.
class SupportingDocumentsCard extends StatefulWidget {
  final BoxDecoration decoration;
  final FetchApi api;
  final int itemId;

  /// The submit page's view: every file is read only.
  final bool submitted;

  const SupportingDocumentsCard({
    super.key,
    required this.decoration,
    required this.api,
    required this.itemId,
    this.submitted = false,
  });

  @override
  State<SupportingDocumentsCard> createState() =>
      _SupportingDocumentsCardState();
}

class _SupportingDocumentsCardState extends State<SupportingDocumentsCard> {
  static const _labels = [
    'SL',
    'Document Type/Name',
    'File',
    'Upload Date',
    'Upload by',
  ];
  static const _flexes = [6, 22, 34, 16, 12];
  static const _inset = 12.0;
  static const _minTableWidth = 640.0;
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  static const _starterNames = [
    'Fabric',
    'Marker',
    'Fabric',
    'Thread',
    'Zipper, button, label',
  ];

  final List<_Document> _documents = [];
  bool _loading = true;
  bool _editable = false;
  String? _error;

  bool get _canEdit => _editable && !widget.submitted;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final itemId = widget.itemId;
    try {
      final result = await widget.api.fetchFabricReviewDocuments(itemId);
      if (!mounted || itemId != widget.itemId) return;
      setState(() {
        _editable = result.editable;
        _documents
          ..clear()
          ..addAll(result.items.map(_Document.fromModel));
        // Keep the existing blank design rows available before the user
        // starts entering documents. They are created on first edit/upload.
        if (_documents.isEmpty && result.editable && !widget.submitted) {
          _documents.addAll(
            _starterNames.map((name) => _Document(name: name)),
          );
        }
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load supporting documents: $error';
      });
    }
  }

  @override
  void didUpdateWidget(covariant SupportingDocumentsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemId != widget.itemId) {
      for (final document in _documents) {
        document.dispose();
      }
      _documents.clear();
      _loading = true;
      _editable = false;
      _error = null;
      _load();
    }
  }

  @override
  void dispose() {
    for (final document in _documents) {
      document.dispose();
    }
    super.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<FabricReviewDocument> _ensureSaved(_Document document) async {
    if (document.id > 0) {
      return FabricReviewDocument(
        id: document.id,
        itemId: widget.itemId,
        documentName: document.name.text.trim(),
        fileUrl: document.fileUrl,
        fileName: document.fileName ?? '',
        fileSize: document.fileSize,
        uploadedAt: document.uploadedAt,
        uploadedByName: document.uploadedBy,
      );
    }
    final pending = document.createRequest;
    if (pending != null) return pending;
    final request = widget.api.createFabricReviewDocument(
      widget.itemId,
      documentName: document.name.text.trim(),
    );
    document.createRequest = request;
    try {
      final saved = await request;
      document.apply(saved);
      return saved;
    } finally {
      document.createRequest = null;
    }
  }

  void _scheduleNameSave(_Document document) {
    if (!_canEdit || document.busy) return;
    document.nameSaveTimer?.cancel();
    document.nameSaveTimer = Timer(const Duration(milliseconds: 500), () {
      _saveName(document);
    });
  }

  Future<void> _saveName(_Document document) async {
    if (!_canEdit || !mounted) return;
    document.nameSaveTimer?.cancel();
    if (document.busy) return;
    setState(() => document.busy = true);
    try {
      if (document.id == 0) {
        await _ensureSaved(document);
      } else {
        final saved = await widget.api.updateFabricReviewDocument(
          widget.itemId,
          document.id,
          documentName: document.name.text.trim(),
        );
        document.apply(saved);
      }
    } catch (error) {
      _message('Could not save document name: $error');
    } finally {
      if (mounted) setState(() => document.busy = false);
    }
  }

  Future<void> _addDocument() async {
    if (!_canEdit) return;
    final document = _Document(name: '');
    setState(() {
      document.busy = true;
      _documents.add(document);
    });
    try {
      final saved = await widget.api.createFabricReviewDocument(
        widget.itemId,
      );
      if (!mounted) return;
      setState(() {
        document.apply(saved);
        document.busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _documents.remove(document);
        document.dispose();
      });
      _message('Could not add a document row: $error');
    }
  }

  Future<void> _pick(_Document document) async {
    if (!_canEdit || document.busy) return;
    final picked = await FilePicker.pickFile();
    if (picked == null || !mounted) return;

    setState(() => document.busy = true);
    try {
      final bytes = await picked.readAsBytes();
      await _ensureSaved(document);
      final fileUrl = await widget.api.uploadFile(bytes, picked.name);
      if (fileUrl.isEmpty) throw StateError('The upload returned no file URL.');
      final saved = await widget.api.updateFabricReviewDocument(
        widget.itemId,
        document.id,
        fileUrl: fileUrl,
        fileName: picked.name,
        fileSize: bytes.length,
      );
      if (!mounted) return;
      setState(() {
        document.apply(saved);
        document.busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => document.busy = false);
      _message('Could not upload the document: $error');
    }
  }

  String _fileSize(int bytes) {
    if (bytes <= 0) return 'Size unknown';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _stamp(DateTime? time) {
    if (time == null) return '-';
    String two(int n) => n.toString().padLeft(2, '0');
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    return '${time.day} ${_months[time.month - 1]}, ${time.year}\n'
        '${two(hour)}:${two(time.minute)} ${time.hour < 12 ? 'AM' : 'PM'}';
  }

  Widget _cell(Widget child) => Builder(
    builder: (context) {
      final laptop = Responsive.getDeviceType(context) == DeviceType.laptop;
      return Container(
        width: double.infinity,
        alignment: Alignment.centerLeft,
        padding: EdgeInsets.only(
          left: laptop ? _inset - 4 : _inset,
          right: laptop ? 4 : _inset,
        ),
        child: child,
      );
    },
  );

  Widget _text(String text) {
    if (!text.contains('\n')) {
      return _cell(
        Text(
          text,
          style: AppTextStyles.tableData,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }
    final lines = text.split('\n');
    return _cell(
      AppSelectionArea(
        child: Text.rich(
          TextSpan(
            text: '${lines.first}\n',
            children: [
              TextSpan(
                text: lines.last,
                style: widget.submitted ? const TextStyle(fontSize: 10) : null,
              ),
            ],
          ),
          style: AppTextStyles.tableData,
        ),
      ),
    );
  }

  Widget _file(_Document document) {
    final name = document.fileName;
    if (document.busy) {
      return _cell(
        const Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (name == null || name.isEmpty) {
      if (!_canEdit) return _text('-');
      return _cell(
        FileUploadCell(
          iconAsset: 'assets/icons/file-plus-02.png',
          onTap: () => _pick(document),
        ),
      );
    }
    return _cell(
      Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.inputFieldBorder),
          boxShadow: widget.submitted
              ? const [
                  BoxShadow(
                    color: Color(0x14000000),
                    offset: Offset(0, 1),
                    blurRadius: 4,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            Image.asset('assets/icons/pdf.png', width: 16, height: 16),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                name,
                style: AppTextStyles.tableData,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Text('| ${_fileSize(document.fileSize)}', style: AppTextStyles.subText),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Download $name',
              onPressed: document.fileUrl.isEmpty
                  ? null
                  : () => saveHostedFile(context, document.fileUrl),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 26, height: 28),
              icon: Image.asset(
                'assets/icons/downloadi.png',
                width: 16,
                height: 16,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTable() {
    final table = ForecastTableWidget(
      enableTextSelection: true,
      selectableHeader: false,
      expandToAvailableWidth: true,
      headerHeight: 45,
      dataRowHeight: 45,
      rowDividerBuilder: (i) => i != _documents.length - 1,
      dataCellPadding: EdgeInsets.zero,
      columns: [
        for (final flex in _flexes) ForecastTableColumn(label: '', flex: flex),
      ],
      rows: [
        for (var i = 0; i < _documents.length; i++)
          [
            _text('${i + 1}'.padLeft(2, '0')),
            _cell(
              Container(
                height: 32,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: AppColors.dropdownBg,
                  borderRadius: BorderRadius.circular(4),
                  border: _canEdit
                      ? Border.all(color: AppColors.inputFieldBorder)
                      : null,
                ),
                child: TextField(
                  key: ObjectKey(_documents[i]),
                  readOnly: !_canEdit || _documents[i].busy,
                  controller: _documents[i].name,
                  onChanged: (_) => _scheduleNameSave(_documents[i]),
                  onEditingComplete: () => _saveName(_documents[i]),
                  style: AppTextStyles.tableData,
                  cursorColor: AppColors.primary,
                  decoration: const InputDecoration.collapsed(
                    hintText: 'Enter here...',
                  ),
                ),
              ),
            ),
            _file(_documents[i]),
            _text(_stamp(_documents[i].uploadedAt)),
            _text(
              _documents[i].uploadedAt == null
                  ? '-'
                  : (_documents[i].uploadedBy.isEmpty
                        ? 'Unknown'
                        : _documents[i].uploadedBy),
            ),
          ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: constraints.maxWidth < _minTableWidth
              ? _minTableWidth
              : constraints.maxWidth,
          child: Stack(
            children: [
              table,
              Positioned(
                top: 1,
                left: 1,
                right: 1,
                height: 44,
                child: Row(
                  children: [
                    for (var i = 0; i < _labels.length; i++)
                      Expanded(
                        flex: _flexes[i],
                        child: Padding(
                          padding: const EdgeInsets.only(left: _inset + 1),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              _labels[i],
                              style: AppTextStyles.tableData,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: widget.decoration,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Supporting documents',
                    style: AppTextStyles.statCardValueMedium.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (_canEdit) const SizedBox(width: 12),
                if (_canEdit)
                  IconButton.filled(
                    tooltip: 'Add document',
                    onPressed: _addDocument,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      fixedSize: const Size(36, 36),
                      minimumSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.add, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_error!, style: AppTextStyles.selectionCardSubtitle)
            else if (_documents.isEmpty)
              Text(
                'No supporting documents available.',
                style: AppTextStyles.selectionCardSubtitle,
              )
            else
              _buildTable(),
          ],
        ),
      ),
    );
  }
}
