import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_saver/file_saver.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;

/// Universal File Downloader with Popup Preview
///
/// A comprehensive file downloader that opens files in popup/new tab
/// for preview before downloading, with fallback download option.
class UniversalFileDownloader {
  /// Downloads or previews a file from the given URL
  ///
  /// [fileUrl] - The URL of the file to download/preview
  /// [customFileName] - Optional custom filename (will auto-detect if null)
  /// [context] - BuildContext for showing loading dialog and snackbars
  /// [openInPopup] - Whether to open in popup/new tab (default: true)
  /// [showLoadingDialog] - Whether to show loading dialog (default: false for popup)
  /// [loadingMessage] - Custom loading message
  static Future<bool> downloadFile({
    required String fileUrl,
    String? customFileName,
    BuildContext? context,
    bool openInPopup = true,
    bool showLoadingDialog = false,
    String loadingMessage = 'Opening file...',
  }) async {
    if (fileUrl.isEmpty) {
      _showError(context, 'No file available to open');
      return false;
    }
    if (kIsWeb && openInPopup) {
      final lower = fileUrl.toLowerCase();

      final notPreviewable = lower.contains('.doc') ||
          lower.contains('.docx') ||
          lower.contains('.zip') ||
          lower.contains('.rar');

      if (notPreviewable) {
        openInPopup = false;
        showLoadingDialog = true;
        loadingMessage = "Downloading file...";
      }
    }

    try {
      // Show loading indicator if context provided and enabled
      if (context != null && showLoadingDialog) {
        _showLoadingDialog(context, loadingMessage);
      }

      bool success = false;

      if (kIsWeb) {
        if (openInPopup) {
          success = await _openFileInPopup(fileUrl);
        } else {
          success = await _downloadFileWeb(fileUrl, customFileName);
        }
      } else {
        success = await _downloadFileMobile(fileUrl);
      }

      // Close loading dialog if it was shown
      if (context != null && showLoadingDialog && Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }

      if (success && context != null && !openInPopup) {
        _showSuccess(context, 'File downloaded successfully');
      }

      return success;
    } catch (e) {
      // Close loading dialog if still open
      if (context != null && showLoadingDialog && Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }

      _showError(context, 'Error opening file: $e');
      return false;
    }
  }

  /// Open file in popup window (Web only)
  static Future<bool> _openFileInPopup(String fileUrl) async {
    try {
      return await launchUrl(
        Uri.parse(fileUrl),
        webOnlyWindowName: '_blank',
      );
    } catch (e) {
      debugPrint('Error opening popup: $e');
      return false;
    }
  }

  /// Download file directly for web platform
  static Future<bool> _downloadFileWeb(
      String fileUrl, String? customFileName) async {
    try {
      final response = await http.get(Uri.parse(fileUrl));

      if (response.statusCode != 200) {
        throw 'Failed to fetch file: ${response.statusCode}';
      }

      final bytes = response.bodyBytes;

      final headerContentType =
          (response.headers['content-type'] ?? '').toLowerCase();
      final headerFileName = _extractFileNameFromHeader(response);

      // Detect excel by header OR url
      final isExcel = headerContentType.contains(
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet') ||
          headerContentType.contains('application/vnd.ms-excel') ||
          FileTypeHelper.isExcelFile(fileUrl);

      // Build filename priority: custom > header > url > default
      String fileName =
          customFileName ?? headerFileName ?? _extractFileName(fileUrl, 'download');

      // If backend sends "..zip" but it's excel, fix it
      if (isExcel) {
        fileName = fileName.replaceAll('.zip', '').replaceAll('.rar', '');
        if (!fileName.toLowerCase().endsWith('.xlsx')) {
          fileName = '$fileName.xlsx';
        }
      }

      final dot = fileName.lastIndexOf('.');
      final name = dot < 0 ? fileName : fileName.substring(0, dot);
      final extension = dot < 0 ? '' : fileName.substring(dot + 1);
      await FileSaver.instance.saveFile(
        name: name.isEmpty ? 'download' : name,
        bytes: bytes,
        fileExtension: extension,
        includeExtension: extension.isNotEmpty,
        mimeType: MimeType.other,
      );
      return true;
    } catch (e) {
      debugPrint("Download error: $e");
      return _openFileInPopup(fileUrl);
    }
  }

  /// Download file for mobile/desktop platforms
  static Future<bool> _downloadFileMobile(String fileUrl) async {
    try {
      final Uri url = Uri.parse(fileUrl);
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
        return true;
      } else {
        throw 'Could not launch $fileUrl';
      }
    } catch (e) {
      return false;
    }
  }

  /// Extract filename from URL or generate one
  static String _extractFileName(String fileUrl,
      [String defaultName = 'download']) {
    try {
      final uri = Uri.parse(fileUrl);
      final qpName = uri.queryParameters['filename'];
      if (qpName != null && qpName.contains('.')) return qpName;

      final segments = uri.pathSegments;
      if (segments.isNotEmpty) {
        final last = segments.last.split('?').first;
        if (last.contains('.')) return last;
      }
    } catch (e) {
      debugPrint('Error extracting filename: $e');
    }

    final extension = _getFileExtension(fileUrl);
    return '$defaultName${extension.isNotEmpty ? extension : '.file'}';
  }

  static String? _extractFileNameFromHeader(http.Response response) {
    final disposition = response.headers['content-disposition'];
    if (disposition == null) return null;

    final regex = RegExp(r'filename="?([^"]+)"?');
    final match = regex.firstMatch(disposition);
    return match?.group(1);
  }

  /// Get file extension from URL
  static String _getFileExtension(String url) {
    final lowerUrl = url.toLowerCase();

    if (lowerUrl.contains('.xlsx')) return '.xlsx';
    if (lowerUrl.contains('.xls')) return '.xls';
    if (lowerUrl.contains('.pdf')) return '.pdf';
    if (lowerUrl.contains('.docx')) return '.docx';
    if (lowerUrl.contains('.doc')) return '.doc';
    if (lowerUrl.contains('.csv')) return '.csv';
    if (lowerUrl.contains('.jpg')) return '.jpg';
    if (lowerUrl.contains('.jpeg')) return '.jpeg';
    if (lowerUrl.contains('.png')) return '.png';
    if (lowerUrl.contains('.gif')) return '.gif';
    if (lowerUrl.contains('.bmp')) return '.bmp';
    if (lowerUrl.contains('.webp')) return '.webp';
    if (lowerUrl.contains('.zip')) return '.zip';
    if (lowerUrl.contains('.rar')) return '.rar';
    if (lowerUrl.contains('.txt')) return '.txt';

    return '';
  }

  /// Show loading dialog
  static void _showLoadingDialog(BuildContext context, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
  }

  /// Show error message
  static void _showError(BuildContext? context, String message) {
    if (context != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 4),
        ),
      );
    }
    debugPrint('Download Error: $message');
  }

  /// Show success message
  static void _showSuccess(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 3),
      ),
    );
  }
}

/// File Type Helper
class FileTypeHelper {
  /// Check if URL points to an image file
  static bool isImageFile(String url) {
    final imageExtensions = ['.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp'];
    final lowerUrl = url.toLowerCase();
    return imageExtensions.any((ext) => lowerUrl.contains(ext));
  }

  /// Check if URL points to an Excel file
  static bool isExcelFile(String url) {
    final lowerUrl = url.toLowerCase();
    return lowerUrl.contains('.xlsx') || lowerUrl.contains('.xls');
  }

  /// Check if URL points to a PDF file
  static bool isPdfFile(String url) {
    return url.toLowerCase().contains('.pdf');
  }

  /// Check if URL points to a Word document
  static bool isDocFile(String url) {
    final lowerUrl = url.toLowerCase();
    return lowerUrl.contains('.doc') || lowerUrl.contains('.docx');
  }

  /// Check if URL points to a CSV file
  static bool isCsvFile(String url) {
    return url.toLowerCase().contains('.csv');
  }

  /// Get appropriate icon for file type
  static IconData getFileIcon(String url) {
    final lowerUrl = url.toLowerCase();

    if (lowerUrl.contains('.pdf')) {
      return Icons.picture_as_pdf;
    } else if (lowerUrl.contains('.xlsx') || lowerUrl.contains('.xls')) {
      return Icons.table_chart;
    } else if (lowerUrl.contains('.doc') || lowerUrl.contains('.docx')) {
      return Icons.description;
    } else if (lowerUrl.contains('.csv')) {
      return Icons.table_view;
    } else if (isImageFile(url)) {
      return Icons.image;
    } else if (lowerUrl.contains('.zip') || lowerUrl.contains('.rar')) {
      return Icons.archive;
    } else if (lowerUrl.contains('.txt')) {
      return Icons.text_snippet;
    } else {
      return Icons.insert_drive_file;
    }
  }

  /// Get appropriate color for file type
  static Color getFileColor(String url) {
    final lowerUrl = url.toLowerCase();

    if (lowerUrl.contains('.pdf')) {
      return Colors.red;
    } else if (lowerUrl.contains('.xlsx') || lowerUrl.contains('.xls')) {
      return Colors.green;
    } else if (lowerUrl.contains('.doc') || lowerUrl.contains('.docx')) {
      return Colors.blue;
    } else if (lowerUrl.contains('.csv')) {
      return Colors.orange;
    } else if (isImageFile(url)) {
      return Colors.purple;
    } else if (lowerUrl.contains('.zip') || lowerUrl.contains('.rar')) {
      return Colors.brown;
    } else if (lowerUrl.contains('.txt')) {
      return Colors.teal;
    } else {
      return Colors.grey;
    }
  }

  /// Get file type display text
  static String getFileTypeText(String url) {
    final lowerUrl = url.toLowerCase();

    if (lowerUrl.contains('.pdf')) {
      return 'PDF';
    } else if (lowerUrl.contains('.xlsx')) {
      return 'XLSX';
    } else if (lowerUrl.contains('.xls')) {
      return 'XLS';
    } else if (lowerUrl.contains('.docx')) {
      return 'DOCX';
    } else if (lowerUrl.contains('.doc')) {
      return 'DOC';
    } else if (lowerUrl.contains('.csv')) {
      return 'CSV';
    } else if (lowerUrl.contains('.jpg') || lowerUrl.contains('.jpeg')) {
      return 'JPG';
    } else if (lowerUrl.contains('.png')) {
      return 'PNG';
    } else if (lowerUrl.contains('.gif')) {
      return 'GIF';
    } else if (lowerUrl.contains('.zip')) {
      return 'ZIP';
    } else if (lowerUrl.contains('.rar')) {
      return 'RAR';
    } else if (lowerUrl.contains('.txt')) {
      return 'TXT';
    } else {
      return 'FILE';
    }
  }
}

/// Downloadable File Widget
///
/// Renders two side-by-side square buttons matching the screenshot:
///
///   ┌──────┐  ┌──────┐
///   │  ↓   │  │ PDF  │   ← file exists
///   │(green)│  │  PDF │
///   │      │  │  ↗   │
///   └──────┘  └──────┘
///
///   ┌──────┐  ┌──────┐
///   │  ↓   │  │  🖼  │   ← no file
///   │(grey)│  │No file│
///   └──────┘  └──────┘
///
/// Left box  → taps to directly DOWNLOAD the file
/// Right box → taps to OPEN / PREVIEW the file in a new tab/popup
class DownloadableFileWidget extends StatelessWidget {
  final String? fileUrl;
  final String label;
  final double height;
  final double width;
  final bool showDownloadButton;

  /// Size of each square box (both boxes are the same size).
  final double boxSize;

  final String? customFileName;
  final VoidCallback? onDownloadStart;
  final VoidCallback? onDownloadComplete;
  final VoidCallback? onDownloadError;

  const DownloadableFileWidget({
    Key? key,
    required this.fileUrl,
    required this.label,
    this.boxSize = 60,
    this.height = 60,
    this.width = 60,
    this.showDownloadButton = true,
    this.customFileName,
    this.onDownloadStart,
    this.onDownloadComplete,
    this.onDownloadError,
  }) : super(key: key);

  bool get _hasFile => fileUrl != null && fileUrl!.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Field label
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        // Two equal-sized boxes
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── LEFT BOX: Download ──────────────────────────────────────────
            _FileBox(
              size: boxSize,
              onTap: _hasFile ? () => _handleDownload(context) : null,
              child: Icon(
                Icons.file_download_outlined,
                color: Colors.green,
                size: 18,
              ),
            ),
            const SizedBox(width: 6),
            // ── RIGHT BOX: Preview / Open ───────────────────────────────────
            _FileBox(
              size: boxSize,
              onTap: _hasFile ? () => _handleOpenFile(context) : null,
              child: _hasFile ? _buildFilePreview() : _buildEmptyState(),
            ),
          ],
        ),
      ],
    );
  }

  // ── Right-box content ────────────────────────────────────────────────────

  /// When a file exists: image thumbnail OR file-type icon stack.
  Widget _buildFilePreview() {
    final isImage = FileTypeHelper.isImageFile(fileUrl!);

    if (isImage) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          children: [
            Image.network(
              fileUrl!,
              width: boxSize,
              height: boxSize,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildFileTypeStack(),
            ),
            Positioned(
              bottom: 2,
              right: 2,
              child: Icon(Icons.open_in_new, size: 12, color: Colors.blue[700]),
            ),
          ],
        ),
      );
    }

    return _buildFileTypeStack();
  }

  /// File icon + type label + open-in-new icon — used for non-image files.
  Widget _buildFileTypeStack() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          FileTypeHelper.getFileIcon(fileUrl!),
          size: 24,
          color: FileTypeHelper.getFileColor(fileUrl!),
        ),
        const SizedBox(height: 2),
        Text(
          FileTypeHelper.getFileTypeText(fileUrl!),
          style: TextStyle(
            fontSize: 8,
            fontWeight: FontWeight.bold,
            color: FileTypeHelper.getFileColor(fileUrl!),
          ),
        ),
        const SizedBox(height: 2),
        Icon(Icons.open_in_new, size: 12, color: Colors.blue[700]),
      ],
    );
  }

  /// When no file is available.
  Widget _buildEmptyState() {
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.image_not_supported, color: Colors.grey, size: 24),
        SizedBox(height: 2),
        Text(
          'No file',
          style: TextStyle(fontSize: 8, color: Colors.grey),
        ),
      ],
    );
  }

  // ── Handlers ─────────────────────────────────────────────────────────────

  /// Left box — direct download (no popup).
  Future<void> _handleDownload(BuildContext context) async {
    onDownloadStart?.call();

    final isExcel = FileTypeHelper.isExcelFile(fileUrl!);

    final success = await UniversalFileDownloader.downloadFile(
      fileUrl: fileUrl!,
      customFileName: customFileName,
      context: context,
      openInPopup: false,
      showLoadingDialog: true,
      loadingMessage: isExcel ? 'Downloading Excel...' : 'Downloading file...',
    );

    if (success) {
      onDownloadComplete?.call();
    } else {
      onDownloadError?.call();
    }
  }

  /// Right box — open / preview in popup or new tab.
  Future<void> _handleOpenFile(BuildContext context) async {
    final isExcel = FileTypeHelper.isExcelFile(fileUrl!);

    await UniversalFileDownloader.downloadFile(
      fileUrl: fileUrl!,
      context: context,
      openInPopup: !isExcel,
      showLoadingDialog: isExcel,
      loadingMessage: isExcel ? 'Downloading Excel...' : 'Opening file...',
    );
  }
}

// ── Private helper widget ───────────────────────────────────────────────────

/// A plain grey rounded square container used for both the download
/// and the preview box. Identical appearance regardless of state.
class _FileBox extends StatelessWidget {
  final double size;
  final Widget child;
  final VoidCallback? onTap;

  const _FileBox({
    required this.size,
    required this.child,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey[300]!),
        ),
        child: Center(child: child),
      ),
    );
  }
}
