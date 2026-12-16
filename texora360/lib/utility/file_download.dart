import 'package:file_saver/file_saver.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/fetchapi.dart';

import 'file_download_stub.dart'
    if (dart.library.js_interop) 'file_download_web.dart';

/// The uploaded file's own name as it can be recovered from its hosted
/// [url] — the name the download saves under, so callers can label a link
/// with the real document ("Sales contract signed.pdf") instead of a
/// guessed one. The stored name is prefixed with `<millis>_<uuid>_` by
/// backend2's uploader, and a Firebase download URL keeps the whole object
/// path in one percent-encoded segment, so the folders are dropped too.
/// Returns '' when [url] carries no usable name.
String remoteFileNameFrom(String url) {
  if (url.isEmpty) return '';
  final uri = Uri.tryParse(url);
  if (uri == null || uri.pathSegments.isEmpty) return '';
  var fileName = Uri.decodeComponent(uri.pathSegments.last);
  final slash = fileName.lastIndexOf('/');
  if (slash >= 0) fileName = fileName.substring(slash + 1);
  return fileName.replaceFirst(RegExp(r'^\d+_[0-9a-fA-F-]{36}_'), '');
}

/// The lowercase extension of [url]'s file ('pdf', 'xlsx', …), or '' when
/// it has none.
String remoteFileExtensionFrom(String url) {
  final name = remoteFileNameFrom(url);
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}

Future<void> downloadRemoteFile(BuildContext context, String url) async {
  if (url.isEmpty) return;
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) {
    _report(context, 'This document has no valid link');
    return;
  }
  var fileName = remoteFileNameFrom(url);
  if (fileName.isEmpty) fileName = 'document';
  final dot = fileName.lastIndexOf('.');
  final name = dot < 0 ? fileName : fileName.substring(0, dot);
  final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();

  // On web the bytes can't be fetched: Firebase Storage serves download URLs
  // without CORS headers, so http.get is blocked by the browser. Let the
  // browser fetch the file itself instead (see file_download_web.dart).
  if (kIsWeb && downloadViaBrowser(url, fileName)) return;

  final mimeType = switch (extension) {
    'pdf' => MimeType.pdf,
    'png' => MimeType.png,
    'jpg' || 'jpeg' || 'jfif' => MimeType.jpeg,
    'txt' => MimeType.text,
    'doc' || 'docx' => MimeType.microsoftWord,
    'xlsx' || 'xlsm' => MimeType.microsoftExcel,
    _ => MimeType.other,
  };
  try {
    final response = await http.get(uri);
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        response.bodyBytes.isEmpty) {
      throw Exception('File download failed');
    }
    await FileSaver.instance.saveFile(
      name: name.isEmpty ? 'document' : name,
      bytes: response.bodyBytes,
      fileExtension: extension,
      includeExtension: extension.isNotEmpty,
      mimeType: mimeType,
    );
  } catch (_) {
    if (!context.mounted) return;
    _report(context, 'Could not download this document');
  }
}

Future<void> saveHostedFile(BuildContext context, String url) async {
  if (url.isEmpty) return;
  var fileName = remoteFileNameFrom(url);
  if (fileName.isEmpty) fileName = 'download';
  final dot = fileName.lastIndexOf('.');
  final name = dot < 0 ? fileName : fileName.substring(0, dot);
  final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  final mimeType = switch (extension) {
    'png' => MimeType.png,
    'jpg' || 'jpeg' || 'jfif' => MimeType.jpeg,
    'webp' => MimeType.webp,
    'gif' => MimeType.gif,
    'pdf' => MimeType.pdf,
    _ => MimeType.other,
  };

  final api = FetchApi();
  try {
    final bytes = await api.downloadHostedFile(url);
    await FileSaver.instance.saveFile(
      name: name.isEmpty ? 'download' : name,
      bytes: bytes,
      fileExtension: extension,
      includeExtension: extension.isNotEmpty,
      mimeType: mimeType,
    );
  } catch (_) {
    if (!context.mounted) return;
    _report(context, 'Could not download this file');
  } finally {
    api.close();
  }
}

Future<void> printHostedFile(BuildContext context, String url) async {
  if (url.isEmpty) return;
  final printableType = switch (remoteFileExtensionFrom(url)) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' || 'jfif' => 'image/jpeg',
    'webp' => 'image/webp',
    'gif' => 'image/gif',
    'txt' => 'text/plain',
    _ => null,
  };
  if (printableType == null || !kIsWeb) {
    _report(context, "This file type can't be printed here — downloading it");
    await saveHostedFile(context, url);
    return;
  }

  final api = FetchApi();
  try {
    final bytes = await api.downloadHostedFile(url);
    if (!printViaBrowser(bytes, printableType)) {
      throw Exception('Printing is not supported');
    }
  } catch (_) {
    if (!context.mounted) return;
    _report(context, 'Could not print this file');
  } finally {
    api.close();
  }
}

void _report(BuildContext context, String message) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
