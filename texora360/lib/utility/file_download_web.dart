import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Hands [url] to the browser via a synthetic `<a download>` click instead of
/// fetching the bytes with `http.get`. Firebase Storage's download URLs do not
/// send CORS headers for XHR/fetch, so the http path always fails on web — a
/// plain navigation is not subject to CORS and downloads the file normally.
bool downloadViaBrowser(String url, String fileName) {
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..target = '_blank'
    ..rel = 'noopener';
  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  return true;
}

bool printViaBrowser(Uint8List bytes, String mimeType) {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final blobUrl = web.URL.createObjectURL(blob);

  final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement;
  iframe.style
    ..position = 'fixed'
    ..right = '0'
    ..bottom = '0'
    ..width = '0'
    ..height = '0'
    ..border = '0';
  iframe.onload = ((web.Event _) {
    iframe.contentWindow?.focus();
    iframe.contentWindow?.print();
    Timer(const Duration(minutes: 1), () {
      iframe.remove();
      web.URL.revokeObjectURL(blobUrl);
    });
  }).toJS;
  iframe.src = blobUrl;
  web.document.body?.appendChild(iframe);
  return true;
}
